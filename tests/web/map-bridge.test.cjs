const {test}=require('node:test');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {runInNewContext}=require('node:vm');
const source=readFileSync(new URL('../../apps/rider_mobile/web/maps/nova-map.js',`file://${__filename}`),'utf8');
const html=readFileSync(new URL('../../apps/rider_mobile/web/maps/nova-map.html',`file://${__filename}`),'utf8');
const tick=()=>new Promise(resolve=>setImmediate(resolve));
function harness(){
  const outgoing=[],scripts=[],styles=[],maps=[];let listener;
  const status={hidden:false,textContent:'',replaceChildren(){},appendChild(){}};
  class Map {
    constructor(options){this.options=options;this.events={};this.sources={};this.layers={};maps.push(this);}
    addControl(){} on(event,callback){this.events[event]=callback;}
    isStyleLoaded(){return true;}getPitch(){return this.options.pitch;}easeTo(options){this.camera=options;}
    getStyle(){return {sources:{},layers:[]};}getSource(id){return this.sources[id];}getLayer(id){return this.layers[id];}
    addSource(id,value){this.sources[id]={...value,setData(data){this.data=data;}};}addLayer(layer){this.layers[layer.id]=layer;}
    fitBounds(bounds,options){this.fitted=options;}setConfigProperty(...args){this.config=args;}setStyle(value){this.style=value;}
  }
  class Marker {setLngLat(){return this;}addTo(){return this;}remove(){}}
  class Bounds {extend(){return this;}}
  const sdk={Map,Marker,LngLatBounds:Bounds,AttributionControl:class{},NavigationControl:class{},ScaleControl:class{}};
  const parent={postMessage(value,origin){outgoing.push({value:JSON.parse(value),origin});}};
  const window={addEventListener(event,callback){if(event==='message')listener=callback;}};
  const document={
    getElementById(){return status;},
    createTextNode(value){return value;},
    createElement(tag){return {tag,setAttribute(){}};},
    querySelector(selector){const href=/href="([^"]+)"/.exec(selector)?.[1];return href&&styles.includes(href)?{href}:null;},
    head:{appendChild(el){
      if(el.tag==='link'){styles.push(el.href);return;}
      if(el.tag==='script'){
        scripts.push(el.src);
        if(el.src.includes('mapbox-gl.js'))window.mapboxgl={...sdk};
        else if(el.src.includes('maplibre-gl.js'))window.maplibregl={...sdk};
        queueMicrotask(()=>el.onload());
      }
    }},
  };
  runInNewContext(source,{URLSearchParams,document,location:{hash:'#id=test-frame',origin:'http://127.0.0.1:8787'},window,parent,console:{error(){throw Error('must not log tokens');}}});
  const send=(extra={},origin='http://127.0.0.1:8787',from=parent)=>listener({origin,source:from,data:JSON.stringify({source:'nova-app',type:'state',mapId:'test-frame',provider:'openfreemap',center:[-89.6237,20.9674],...extra})});
  return {maps,scripts,styles,outgoing,status,window,send};
}
test('page does not preload any map renderer before a provider is chosen',()=>{
  assert.doesNotMatch(html,/vendor\/(?:maplibre|mapbox)-gl\.(?:js|css)/);
});
test('handshake isolates origin, sender and frame before initializing provider',async()=>{
  const h=harness();assert.equal(h.maps.length,0);assert.equal(h.outgoing[0].value.mapId,'test-frame');
  h.send({},'https://foreign.example');h.send({},undefined,{});h.send({mapId:'other-frame'});await tick();
  assert.equal(h.maps.length,0);assert.equal(h.scripts.length,0);assert.equal(h.styles.length,0);
  h.send();await tick();
  assert.equal(h.maps.length,1);assert.deepEqual(h.scripts,['../vendor/maplibre-gl.js']);assert.deepEqual(h.styles,['../vendor/maplibre-gl.css']);
  assert.equal(h.window.mapboxgl,undefined);assert.match(h.maps[0].options.style,/openfreemap/);
});
test('route geometry reaches map and clearing removes endpoint markers',async()=>{
  const h=harness();h.send();await tick();h.maps[0].events.load();
  h.send({route:[[-89.6237,20.9674],[-89.6205,20.968]]});
  assert.equal(h.maps[0].sources['nova-route'].data.geometry.coordinates.length,2);assert.ok(h.maps[0].fitted);
  h.send({route:[]});assert.equal(h.maps[0].sources['nova-route'].data.features.length,0);
});
test('Mapbox requires an explicit public token and loads only the Mapbox renderer',async()=>{
  const h=harness();h.send({provider:'mapbox',mapboxToken:'sk.secret-not-allowed'});await tick();
  assert.equal(h.maps.length,0);assert.equal(h.scripts.length,0);assert.equal(h.styles.length,0);assert.ok(h.outgoing.some(m=>m.value.type==='error'));
  const configured=harness();configured.send({provider:'mapbox',mapboxToken:'pk.synthetic-test-only'});
  await tick();
  assert.deepEqual(configured.scripts,['../vendor/mapbox-gl.js']);assert.deepEqual(configured.styles,['../vendor/mapbox-gl.css']);
  assert.equal(configured.window.maplibregl,undefined);assert.equal(configured.maps.length,1);
  assert.equal(configured.maps[0].options.style,'mapbox://styles/mapbox/standard');
  assert.equal(configured.window.mapboxgl.accessToken,'pk.synthetic-test-only');
  assert.ok(!configured.outgoing.some(m=>JSON.stringify(m).includes('pk.synthetic')));
});
