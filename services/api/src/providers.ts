import { BadGatewayException, BadRequestException, HttpException } from '@nestjs/common';
import { Coordinates, Mode, Place, Route } from './types';
import { randomUUID } from 'node:crypto';

export interface GeoProvider {
  places(query:string, mode:Mode):Promise<Place[]>;
  routes(coordinates:Coordinates, mode:Mode):Promise<Route[]>;
}
// Synthetic test catalog. These positions are fixture coordinates, not asserted POIs.
const DEMO_PLACES:Place[] = [
  {id:'demo-centro',name:'Centro · punto demo',address:'Escenario sintético de pruebas en Mérida',latitude:20.9674,longitude:-89.6237,source:'NOVA synthetic fixture'},
  {id:'demo-norte',name:'Norte · punto demo',address:'Escenario sintético; no es una dirección verificada',latitude:21.016,longitude:-89.612,source:'NOVA synthetic fixture'},
  {id:'demo-parque',name:'Parque · punto demo',address:'Escenario sintético; no es una dirección verificada',latitude:20.986,longitude:-89.63,source:'NOVA synthetic fixture'},
  {id:'demo-terminal',name:'Terminal · punto demo',address:'Escenario sintético; no representa terminal real',latitude:20.951,longitude:-89.632,source:'NOVA synthetic fixture'},
];
export function checkCoordinates(c:Coordinates) {
  for (const [key,v] of Object.entries(c).filter(([k])=>k!=='stops')) if (!Number.isFinite(v)) throw new BadRequestException(`Coordenada inválida: ${key}`);
  if ([c.originLat,c.destinationLat].some(v=>v<20.7||v>21.3) || [c.originLng,c.destinationLng].some(v=>v< -90||v> -89.2)) throw new BadRequestException('La prueba local solo admite puntos en el área de Mérida.');
  if(c.stops!==undefined && (!Array.isArray(c.stops)||c.stops.length>3||c.stops.some(p=>!p||!Number.isFinite(p.latitude)||!Number.isFinite(p.longitude)||p.latitude<20.7||p.latitude>21.3||p.longitude< -90||p.longitude> -89.2))) throw new BadRequestException('Paradas inválidas. Máximo tres en Mérida.');
  if (Math.abs(c.originLat-c.destinationLat)+Math.abs(c.originLng-c.destinationLng)<0.00005) throw new BadRequestException('El origen y destino deben ser distintos.');
}
export class PublicGeoProvider implements GeoProvider {
  private cache = new Map<string,{until:number,value:unknown}>();
  private inFlight = new Map<string,Promise<unknown>>();
  private requestAt = Number.NEGATIVE_INFINITY;
  constructor(private readonly fetcher:typeof fetch = fetch, private readonly now:()=>number = Date.now) {}
  private async request<T>(url:string):Promise<T> {
    const cached=this.cache.get(url); if(cached && cached.until>this.now()) return cached.value as T;
    const running=this.inFlight.get(url); if(running) return running as Promise<T>;
    if(this.now()-this.requestAt<500) throw new HttpException('Espera un momento antes de volver a consultar al proveedor.',429);
    this.requestAt=this.now();
    const work=(async()=>{
      try {
        const response=await this.fetcher(url,{signal:AbortSignal.timeout(10000),headers:{'User-Agent':'NOVA-Mobility-Local-Development/0.2 (sandbox only)','Accept':'application/json'}});
        if(!response.ok) throw new Error('upstream');
        const reader=response.body?.getReader();if(!reader)throw new Error('empty');
        let bytes=0;const chunks:Uint8Array[]=[];try{while(true){const chunk=await reader.read();if(chunk.done)break;bytes+=chunk.value.byteLength;if(bytes>2_000_000){await reader.cancel();throw new Error('size');}chunks.push(chunk.value);}}finally{reader.releaseLock();}
        const raw=Buffer.concat(chunks).toString('utf8');
        const data=JSON.parse(raw) as T;
        if(this.cache.size>=100) this.cache.delete(this.cache.keys().next().value!);
        this.cache.set(url,{until:this.now()+300_000,value:data}); return data;
      }catch { throw new BadGatewayException('Proveedor cartográfico no disponible. Reintenta o elige explícitamente el modo demo.'); }
      finally { this.inFlight.delete(url); }
    })();
    this.inFlight.set(url,work); return work;
  }
  async places(query:string, mode:Mode):Promise<Place[]> {
    const q=query.trim(); if(q.length<2||q.length>120) throw new BadRequestException('La búsqueda debe contener entre 2 y 120 caracteres.');
    if(mode==='demo') { const lower=q.toLocaleLowerCase('es'); return DEMO_PLACES.filter(p=>`${p.name} ${p.address}`.toLocaleLowerCase('es').includes(lower)); }
    const url=new URL('https://photon.komoot.io/api/'); url.searchParams.set('q',q); url.searchParams.set('limit','6');url.searchParams.set('lat','20.9674');url.searchParams.set('lon','-89.6237');url.searchParams.set('bbox','-90,20.7,-89.2,21.3');url.searchParams.set('lang','default');
    const data=await this.request<{features?:Array<{geometry:{coordinates:number[]};properties:Record<string,unknown>}>}>(url.toString());
    if(!Array.isArray(data.features))throw new BadGatewayException('Respuesta de búsqueda inválida.');
    return data.features.flatMap((f)=>{
      const [longitude,latitude]=f.geometry?.coordinates??[];
      if(!Number.isFinite(latitude)||!Number.isFinite(longitude)||latitude<20.7||latitude>21.3||longitude< -90||longitude> -89.2)return [];
      const p=f.properties; const name=String(p.name??p.street??'Punto de OpenStreetMap');
      const address=[p.street,p.housenumber,p.district,p.city,p.state].filter(Boolean).join(', ');
      return [{id:`osm-${p.osm_type??''}-${p.osm_id??`${longitude},${latitude}`}`,name,address,latitude,longitude,source:'Photon / OpenStreetMap contributors'}];
    });
  }
  async routes(c:Coordinates,mode:Mode):Promise<Route[]> {
    checkCoordinates(c);
    if(mode==='demo') {
      const points=[[c.originLng,c.originLat],...(c.stops??[]).map(p=>[p.longitude,p.latitude]),[c.destinationLng,c.destinationLat]];
      let distance=0;const line:number[][]=[points[0]];for(let i=1;i<points.length;i++){distance+=Math.round(Math.abs(points[i][1]-points[i-1][1])*111000+Math.abs(points[i][0]-points[i-1][0])*103000);line.push([points[i-1][0],points[i][1]],points[i]);}
      return [{id:randomUUID(),distanceMeters:distance,durationSeconds:Math.max(60,Math.round(distance/6.5)),geometry:{type:'LineString',coordinates:line},source:'NOVA synthetic orthogonal fixture · no street routing',synthetic:true}];
    }
    const coords=[[c.originLng,c.originLat],...(c.stops??[]).map(p=>[p.longitude,p.latitude]),[c.destinationLng,c.destinationLat]].map(p=>p.join(',')).join(';');
    const url=`https://router.project-osrm.org/route/v1/driving/${coords}?alternatives=true&steps=false&overview=full&geometries=geojson`;
    const data=await this.request<{code:string;routes?:Array<{distance:number;duration:number;geometry:Route['geometry']}>}>(url);
    if(data.code!=='Ok'||!data.routes?.length) throw new BadGatewayException('No se encontró una ruta por calles entre esos puntos.');
    return data.routes.slice(0,3).map(r=>{
      if(!Number.isFinite(r.distance)||r.distance<=0||r.distance>300000||!Number.isFinite(r.duration)||r.duration<=0||r.duration>86400||r.geometry?.type!=='LineString'||!Array.isArray(r.geometry.coordinates)||r.geometry.coordinates.length<2||r.geometry.coordinates.length>10000||r.geometry.coordinates.some(p=>!Array.isArray(p)||p.length<2||!Number.isFinite(p[0])||!Number.isFinite(p[1])||Math.abs(p[0])>180||Math.abs(p[1])>90)) throw new BadGatewayException('Respuesta de ruta inválida.');
      return {id:randomUUID(),distanceMeters:Math.round(r.distance),durationSeconds:Math.round(r.duration),geometry:r.geometry,source:'OSRM / OpenStreetMap contributors · sin tráfico en tiempo real',synthetic:false};
    });
  }
}
