import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync,rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { BookingService } from '../src/booking.service';
import { PublicGeoProvider,GeoProvider } from '../src/providers';
import { loadPricing } from '../src/pricing';
const coordinates={originLat:20.9674,originLng:-89.6237,destinationLat:21.016,destinationLng:-89.612};
const session='test_session_123456789';
function error(status:number){return (e:unknown)=>typeof e==='object'&&e!==null&&'getStatus' in e&&(e as {getStatus:()=>number}).getStatus()===status;}
test('server computes integer fares, ignores forged monetary fields and enforces quote ownership',async()=>{
 const s=new BookingService(':memory:');try{const owner=s.owner(session);const route=(await s.routes(owner,coordinates,'demo')).routes[0];const quote=s.quote(owner,{routeId:route.id,category:'nova',amountMinor:1,distanceMeters:1});assert.equal(quote.amountMinor,Object.values(quote.breakdown).reduce((a,b)=>a+b,0));assert.ok(Number.isInteger(quote.amountMinor)&&quote.amountMinor>2500);assert.throws(()=>s.quote(s.owner('another_session_1234567'),{routeId:route.id,category:'nova'}),error(404));assert.throws(()=>s.quote(owner,{routeId:route.id,category:'green'}),error(400));assert.throws(()=>s.quote(owner,{routeId:route.id,category:['nova']}),error(400));}finally{s.close();}
});
test('quote expiration is server authoritative and local booking idempotency survives expiry',async()=>{
 let now=Date.now();const s=new BookingService(':memory:',undefined,()=>now);try{const owner=s.owner(session),r=(await s.routes(owner,coordinates,'demo')).routes[0],q=s.quote(owner,{routeId:r.id,category:'xl'});const body={quoteId:q.id,idempotencyKey:'idempotency_test_123456',originLabel:'Origen demo',destinationLabel:'Destino demo'};const first=s.book(owner,body);now+=125000;assert.deepEqual(s.book(owner,body),first);assert.throws(()=>s.book(owner,{...body,idempotencyKey:'another_idempotency_123'}),error(410));assert.equal(s.bookings(owner).bookings.length,1);}finally{s.close();}
});
test('same quote cannot create duplicate booking with different key, and key cannot change quote',async()=>{
 const s=new BookingService(':memory:');try{const owner=s.owner(session),r=(await s.routes(owner,coordinates,'demo')).routes[0];const q=s.quote(owner,{routeId:r.id,category:'comfort'});const body={quoteId:q.id,idempotencyKey:'idempotency_test_123456',originLabel:'Origen',destinationLabel:'Destino'};const first=s.book(owner,body);assert.equal(s.book(owner,body).id,first.id);assert.throws(()=>s.book(owner,{...body,idempotencyKey:'different_key_12345678'}),error(409));const q2=s.quote(owner,{routeId:r.id,category:'comfort'});assert.throws(()=>s.book(owner,{...body,quoteId:q2.id}),error(409));assert.equal(s.cancel(owner,first.id).status,'CANCELLED_SANDBOX');assert.equal(s.cancel(owner,first.id).status,'CANCELLED_SANDBOX');assert.throws(()=>s.cancel(s.owner('another_session_1234567'),first.id),error(404));}finally{s.close();}
});
test('durable bookings persist across service restart, including notes and stop itinerary',async()=>{
 const dir=mkdtempSync(join(tmpdir(),'nova-api-test-')),path=join(dir,'test.sqlite');let s=new BookingService(path);try{const owner=s.owner(session);const r=(await s.routes(owner,{...coordinates,stops:[{latitude:20.986,longitude:-89.63}]},'demo')).routes[0];const q=s.quote(owner,{routeId:r.id,category:'nova'});const b=s.book(owner,{quoteId:q.id,idempotencyKey:'persistent_key_1234567',originLabel:'Origen',destinationLabel:'Destino',entranceNote:'Puerta norte',preferences:'Sin conversación',stopLabels:['Parada demo']});s.close();s=new BookingService(path);assert.equal(s.bookings(owner).bookings[0].id,b.id);assert.equal((s.bookings(owner).bookings[0] as unknown as {entranceNote:string}).entranceNote,'Puerta norte');}finally{s.close();rmSync(dir,{recursive:true,force:true});}
});
test('scheduled requests, coordinates and notes are validated',async()=>{
 let now=Date.now();const s=new BookingService(':memory:',undefined,()=>now);try{const owner=s.owner(session);await assert.rejects(s.routes(owner,{...coordinates,originLat:0},'demo'),error(400));await assert.rejects(s.routes(owner,{...coordinates,stops:Array(4).fill({latitude:21,longitude:-89.6})},'demo'),error(400));const r=(await s.routes(owner,coordinates,'demo')).routes[0],q=s.quote(owner,{routeId:r.id,category:'nova'});const b={quoteId:q.id,idempotencyKey:'idempotency_test_123456',originLabel:'Origen',destinationLabel:'Destino'};assert.throws(()=>s.book(owner,{...b,scheduledAt:new Date(now+60000).toISOString()}),error(400));assert.throws(()=>s.book(owner,{...b,entranceNote:'x'.repeat(201)}),error(400));assert.ok(s.book(owner,{...b,scheduledAt:new Date(now+600000).toISOString()}).scheduledAt);}finally{s.close();}
});
test('live upstream failure never silently substitutes a synthetic route',async()=>{
 const provider=new PublicGeoProvider(async()=>{throw new Error('offline');});await assert.rejects(provider.routes(coordinates,'live'),error(502));const route=(await provider.routes(coordinates,'demo'))[0];assert.equal(route.synthetic,true);assert.match(route.source,/synthetic/);
});
test('live API responses are validated, bounded and provider requests cached',async()=>{
 let count=0;const fetcher=async()=>{count++;return new Response(JSON.stringify({code:'Ok',routes:[{distance:2300,duration:450,geometry:{type:'LineString',coordinates:[[-89.62,20.96],[-89.6,20.98]]}}]}));};const p=new PublicGeoProvider(fetcher as typeof fetch);const r=await p.routes(coordinates,'live');assert.equal(r[0].synthetic,false);await p.routes(coordinates,'live');assert.equal(count,1);
});
test('session identifier rejects short or potentially identifying input, and configurable rules validate',()=>{
 const s=new BookingService(':memory:');try{assert.throws(()=>s.owner('9991234567'),error(401));assert.throws(()=>s.owner('name@example.com'),error(401));assert.match(s.owner(session),/^[0-9a-f]{64}$/);assert.throws(()=>loadPricing('{"version":"x","taxBasisPoints":-1}'));}finally{s.close();}
});
test('idempotency request fingerprint detects changed schedule, labels and notes',async()=>{
 const s=new BookingService(':memory:');try{const owner=s.owner(session),r=(await s.routes(owner,coordinates,'demo')).routes[0],q=s.quote(owner,{routeId:r.id,category:'nova'});const body={quoteId:q.id,idempotencyKey:'fingerprint_key_123456',originLabel:'Origen',destinationLabel:'Destino'};s.book(owner,body);assert.throws(()=>s.book(owner,{...body,destinationLabel:'Otro destino'}),error(409));assert.throws(()=>s.book(owner,{...body,entranceNote:'Otra puerta'}),error(409));}finally{s.close();}
});
test('seven day retention removes bookings and unreferenced quote/route geometry',async()=>{
 let now=Date.now();const s=new BookingService(':memory:',undefined,()=>now);try{const owner=s.owner(session),r=(await s.routes(owner,coordinates,'demo')).routes[0],q=s.quote(owner,{routeId:r.id,category:'nova'});s.book(owner,{quoteId:q.id,idempotencyKey:'retention_key_12345678',originLabel:'Origen',destinationLabel:'Destino'});now+=8*86400000;assert.equal(s.bookings(owner).bookings.length,0);assert.equal((s.db.prepare('SELECT COUNT(*) AS n FROM routes').get() as {n:number}).n,0);assert.equal((s.db.prepare('SELECT COUNT(*) AS n FROM quotes').get() as {n:number}).n,0);}finally{s.close();}
});
test('malformed upstream geometry, unsafe duration and oversized response are rejected',async()=>{
 for(const value of [{code:'Ok',routes:[{distance:2000,duration:500,geometry:{type:'LineString',coordinates:[[null,21],[-89,21]]}}]},{code:'Ok',routes:[{distance:2000,duration:1e100,geometry:{type:'LineString',coordinates:[[-89,21],[-89.6,21]]}}]}]){const p=new PublicGeoProvider((async()=>new Response(JSON.stringify(value))) as typeof fetch);await assert.rejects(p.routes(coordinates,'live'),error(502));}
 const p=new PublicGeoProvider((async()=>new Response('x'.repeat(2_000_001))) as typeof fetch);await assert.rejects(p.routes(coordinates,'live'),error(502));
});
