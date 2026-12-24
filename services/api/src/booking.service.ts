import { BadRequestException, ConflictException, GoneException, NotFoundException, UnauthorizedException } from '@nestjs/common';
import { createHash, randomUUID } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { Coordinates, Category, Mode, Route, Quote, Booking } from './types';
import { GeoProvider, PublicGeoProvider } from './providers';
import {computeFare,defaultPricing,PricingRules,resolvePricing,ResolvedPricingRules} from './pricing';

type Row = { owner:string; payload:string; expires:number; quote_id?:string;request_hash?:string };
export class BookingService {
  readonly db:DatabaseSync;
  private readonly maintenance:ReturnType<typeof setInterval>;
  private readonly rules:ResolvedPricingRules;
  constructor(path='work/nova.sqlite',private readonly geo:GeoProvider=new PublicGeoProvider(),private readonly now:()=>number=Date.now,pricing:PricingRules=defaultPricing){
    this.rules=resolvePricing(pricing);
    if(path!==':memory:')mkdirSync(dirname(path),{recursive:true});
    this.db=new DatabaseSync(path);
    this.db.exec(`PRAGMA foreign_keys=ON; PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS routes(id TEXT PRIMARY KEY,owner TEXT NOT NULL,payload TEXT NOT NULL,expires INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS quotes(id TEXT PRIMARY KEY,owner TEXT NOT NULL,route_id TEXT NOT NULL REFERENCES routes(id),payload TEXT NOT NULL,expires INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS bookings(id TEXT PRIMARY KEY,owner TEXT NOT NULL,quote_id TEXT NOT NULL UNIQUE REFERENCES quotes(id),idempotency_key TEXT NOT NULL,payload TEXT NOT NULL,expires INTEGER NOT NULL,request_hash TEXT NOT NULL,UNIQUE(owner,idempotency_key));`);
    const columns=this.db.prepare('PRAGMA table_info(bookings)').all() as {name:string}[];
    if(!columns.some(c=>c.name==='request_hash'))this.db.exec("ALTER TABLE bookings ADD COLUMN request_hash TEXT NOT NULL DEFAULT ''");
    this.prune();
    this.maintenance=setInterval(()=>this.prune(),60000);this.maintenance.unref();
  }
  close(){clearInterval(this.maintenance);this.db.close();}
  onModuleDestroy(){this.close();}
  private prune(){
    this.db.prepare('DELETE FROM bookings WHERE expires<=?').run(this.now());
    this.db.prepare('DELETE FROM quotes WHERE expires<=? AND NOT EXISTS(SELECT 1 FROM bookings b WHERE b.quote_id=quotes.id)').run(this.now());
    this.db.prepare('DELETE FROM routes WHERE expires<=? AND NOT EXISTS(SELECT 1 FROM quotes q WHERE q.route_id=routes.id)').run(this.now());
  }
  owner(header:unknown):string {
    if(typeof header!=='string'||!/^[a-zA-Z0-9_-]{16,128}$/.test(header))throw new UnauthorizedException('Se requiere una sesión local válida.');
    return createHash('sha256').update(header).digest('hex');
  }
  mode(raw:unknown):Mode {if(raw===undefined||raw==='live')return 'live';if(raw==='demo')return 'demo';throw new BadRequestException('Modo inválido. Usa live o demo.');}
  async places(q:unknown,rawMode:unknown){if(typeof q!=='string')throw new BadRequestException('Falta búsqueda.');const mode=this.mode(rawMode);return {places:await this.geo.places(q,mode),mode};}
  async routes(owner:string,c:Coordinates,rawMode:unknown){
    const mode=this.mode(rawMode); const routes=await this.geo.routes(c,mode);
    const statement=this.db.prepare('INSERT INTO routes(id,owner,payload,expires)VALUES(?,?,?,?)');
    for(const route of routes)statement.run(route.id,owner,JSON.stringify({...route,mode,itinerary:c}),this.now()+600000);
    return {routes,mode};
  }
  private owned(table:'routes'|'quotes'|'bookings',id:string,owner:string,checkExpiry=true):Row {
    const row=this.db.prepare(`SELECT * FROM ${table} WHERE id=? AND owner=?`).get(id,owner) as Row|undefined;
    if(!row)throw new NotFoundException('Recurso no encontrado para esta sesión.');
    if(checkExpiry&&row.expires<=this.now())throw new GoneException('La ruta o cotización expiró. Vuelve a calcularla.');
    return row;
  }
  quote(owner:string,body:Record<string,unknown>):Quote {
    if(!body||typeof body!=='object'||Array.isArray(body))throw new BadRequestException('Solicitud inválida.');
    if(typeof body.routeId!=='string')throw new BadRequestException('Falta routeId.');
    if(typeof body.category!=='string'||!['nova','comfort','xl'].includes(body.category))throw new BadRequestException('Categoría no disponible para esta prueba.');
    const category=body.category as Category;
    const route=JSON.parse(this.owned('routes',body.routeId,owner).payload) as Route&{mode:Mode};
    let fare;try{fare=computeFare(this.rules,category,route.distanceMeters,route.durationSeconds);}catch{throw new BadRequestException('Cotización fuera del rango monetario permitido.');}
    const quote={id:randomUUID(),routeId:route.id,category,currency:'MXN' as const,amountMinor:fare.amountMinor,breakdown:fare.breakdown,expiresAt:new Date(this.now()+120000).toISOString(),pricingVersion:fare.pricingVersion,mode:route.mode,distanceMeters:route.distanceMeters,durationSeconds:route.durationSeconds,commissionBasisPoints:fare.commissionBasisPoints,commissionMinor:fare.commissionMinor,netMinor:fare.netMinor};
    this.db.prepare('INSERT INTO quotes(id,owner,route_id,payload,expires)VALUES(?,?,?,?,?)').run(quote.id,owner,quote.routeId,JSON.stringify(quote),this.now()+120000);
    return quote;
  }
  book(owner:string,body:Record<string,unknown>):Booking {
    if(!body||typeof body!=='object'||Array.isArray(body))throw new BadRequestException('Solicitud inválida.');
    const {quoteId,idempotencyKey}=body;
    if(typeof quoteId!=='string'||typeof idempotencyKey!=='string'||!/^[a-zA-Z0-9_-]{16,128}$/.test(idempotencyKey))throw new BadRequestException('Se requieren quoteId e idempotencyKey válidos.');
    const requestHash=createHash('sha256').update(JSON.stringify([quoteId,body.originLabel,body.destinationLabel,body.scheduledAt??null,body.stopLabels??[],body.entranceNote??'',body.preferences??'',body.paymentMethod??'cash'])).digest('hex');
    const prior=this.db.prepare('SELECT * FROM bookings WHERE owner=? AND idempotency_key=?').get(owner,idempotencyKey) as Row|undefined;
    if(prior){if(prior.quote_id!==quoteId||prior.request_hash!==requestHash)throw new ConflictException('La clave de idempotencia pertenece a otra solicitud.');return JSON.parse(prior.payload) as Booking;}
    const string=(key:string,required=false,max=200)=>{const v=body[key];if(v===undefined&&!required)return '';if(typeof v!=='string'||v.length>max||(required&&!v.trim()))throw new BadRequestException(`Campo inválido: ${key}`);return v.trim();};
    const originLabel=string('originLabel',true,160),destinationLabel=string('destinationLabel',true,160),entranceNote=string('entranceNote'),preferences=string('preferences');
    const paymentMethod=body.paymentMethod??'cash';if(typeof paymentMethod!=='string'||!['cash','test_card'].includes(paymentMethod))throw new BadRequestException('Método de pago sandbox inválido.');
    const stopLabels=body.stopLabels??[];
    if(!Array.isArray(stopLabels)||stopLabels.length>3||stopLabels.some(v=>typeof v!=='string'||v.length>160))throw new BadRequestException('Paradas inválidas. Máximo tres.');
    let scheduledAt:string|null=null;
    if(body.scheduledAt!==undefined&&body.scheduledAt!==null){const date=typeof body.scheduledAt==='string'?Date.parse(body.scheduledAt):NaN;if(!Number.isFinite(date)||date<this.now()+300000||date>this.now()+30*86400000)throw new BadRequestException('Programa entre cinco minutos y treinta días en el futuro.');scheduledAt=new Date(date).toISOString();}
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const quote=JSON.parse(this.owned('quotes',quoteId,owner).payload) as Quote;
      if(this.db.prepare('SELECT id FROM bookings WHERE quote_id=?').get(quoteId))throw new ConflictException('Esta cotización ya fue utilizada.');
      const route=JSON.parse(this.owned('routes',quote.routeId,owner,false).payload) as Route;
      const booking={id:randomUUID(),status:'CONFIRMED_SANDBOX' as const,quote,originLabel,destinationLabel,scheduledAt,createdAt:new Date(this.now()).toISOString(),mode:quote.mode,sandbox:true as const,entranceNote,preferences,stopLabels,paymentMethod,cancellationFeeMinor:0,route};
      this.db.prepare('INSERT INTO bookings(id,owner,quote_id,idempotency_key,payload,expires,request_hash)VALUES(?,?,?,?,?,?,?)').run(booking.id,owner,quoteId,idempotencyKey,JSON.stringify(booking),Math.max(this.now(),scheduledAt?Date.parse(scheduledAt):0)+7*86400000,requestHash);
      this.db.exec('COMMIT');return booking;
    }catch(error){this.db.exec('ROLLBACK');throw error;}
  }
  bookings(owner:string){this.prune();return {bookings:(this.db.prepare('SELECT payload FROM bookings WHERE owner=? ORDER BY rowid DESC').all(owner) as {payload:string}[]).map(r=>JSON.parse(r.payload) as Booking)};}
  tripSource(owner:string,quoteId:string):{quote:Quote;route:Route}{const quote=JSON.parse(this.owned('quotes',quoteId,owner).payload) as Quote;const route=JSON.parse(this.owned('routes',quote.routeId,owner,false).payload) as Route;return{quote,route};}
  bookingFor(owner:string,id:string):Booking{if(typeof id!=='string'||!id||id.length>80)throw new BadRequestException('Reserva inválida.');return JSON.parse(this.owned('bookings',id,owner,false).payload) as Booking;}
  cancel(owner:string,id:string):Booking {const row=this.owned('bookings',id,owner,false);const booking=JSON.parse(row.payload) as Booking;booking.status='CANCELLED_SANDBOX';this.db.prepare('UPDATE bookings SET payload=? WHERE id=? AND owner=?').run(JSON.stringify(booking),id,owner);return booking;}
}
