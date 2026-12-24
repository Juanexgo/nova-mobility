import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app';
test('real HTTP boundary rejects unauthorized owners, enforces idempotency under concurrent requests and rejects remote Origin',async()=>{
 process.env.NOVA_DB_PATH=':memory:';const app=await createApp();await app.listen(0,'127.0.0.1');const base=await app.getUrl();
 const headers={'Content-Type':'application/json','x-nova-session':'http_test_session_12345'};
 const post=async(path:string,body:unknown)=>fetch(base+path,{method:'POST',headers,body:JSON.stringify(body)});
 try{
  assert.equal((await fetch(base+'/bookings')).status,401);
  assert.equal((await fetch(base+'/health',{headers:{Origin:'https://untrusted.example'}})).status,403);
  const health=await (await fetch(base+'/health')).json() as {realDispatch:boolean};assert.equal(health.realDispatch,false);
  const response=await fetch(base+'/routes?originLat=20.9674&originLng=-89.6237&destinationLat=21.016&destinationLng=-89.612&mode=demo',{headers});assert.equal(response.status,200);
  const routes=await response.json() as {routes:Array<{id:string}>};const quote=await (await post('/quotes',{routeId:routes.routes[0].id,category:'nova'})).json() as {id:string};
  const body={quoteId:quote.id,idempotencyKey:'concurrent_key_12345678',originLabel:'Origen demo',destinationLabel:'Destino demo'};
  const responses=await Promise.all(Array.from({length:6},()=>post('/bookings',body)));assert.ok(responses.every(r=>r.status===201));const bookings=await Promise.all(responses.map(r=>r.json() as Promise<{id:string}>));assert.equal(new Set(bookings.map(b=>b.id)).size,1);
  const list=await (await fetch(base+'/bookings',{headers})).json() as {bookings:unknown[]};assert.equal(list.bookings.length,1);
  assert.equal((await fetch(base+'/bookings',{headers:{'x-nova-session':'different_owner_123456'}})).status,200);
  const cancelled=await (await post(`/bookings/${bookings[0].id}/cancel`,{})).json() as {status:string};assert.equal(cancelled.status,'CANCELLED_SANDBOX');
 }finally{await app.close();delete process.env.NOVA_DB_PATH;}
});
