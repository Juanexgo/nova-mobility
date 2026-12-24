'use strict';
(() => {
  const mapId = new URLSearchParams(location.hash.slice(1)).get('id');
  const status = document.getElementById('status');
  const notify = (type, data = {}) => parent.postMessage(JSON.stringify({source: 'nova-map', mapId, type, ...data}), location.origin);
  let map, sdk, state = {}, starting = false, isMapbox = false, dark = false;
  let routeFingerprint = '', centerFingerprint = '', markers = [], selection;
  const style = () => isMapbox ? 'mapbox://styles/mapbox/standard' : `https://tiles.openfreemap.org/styles/${dark ? 'dark' : 'liberty'}`;

  function showError() {
    status.replaceChildren(document.createTextNode('No fue posible cargar la cartografía. '));
    const retry = document.createElement('button');
    retry.textContent = 'Reintentar';
    retry.onclick = () => {
      status.textContent = 'Reintentando…';
      if (map) map.setStyle(style());
      else { starting = false; void initialize(); }
    };
    status.appendChild(retry);
    status.hidden = false;
    notify('error');
  }

  // Load only the active renderer: MapLibre GL 6 marks built-in Set/Error and breaks Mapbox GL's worker messages if both share a page.
  async function loadSdk(mapbox) {
    const name = mapbox ? 'mapboxgl' : 'maplibregl';
    if (window[name]) return window[name];
    const cssHref = mapbox ? 'https://api.mapbox.com/mapbox-gl-js/v3.37.1/mapbox-gl.css' : '../vendor/maplibre-gl.css';
    if (!document.querySelector(`link[href="${cssHref}"]`)) {
      const css = document.createElement('link');
      css.rel = 'stylesheet'; css.href = cssHref; document.head.appendChild(css);
    }
    await new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = mapbox ? 'https://api.mapbox.com/mapbox-gl-js/v3.37.1/mapbox-gl.js' : '../vendor/maplibre-gl.js';
      script.onload = resolve; script.onerror = reject;
      document.head.appendChild(script);
    });
    if (!window[name]) throw new Error('Map renderer unavailable');
    return window[name];
  }

  async function initialize() {
    if (map || starting) return;
    starting = true;
    try {
      isMapbox = state.provider === 'mapbox';
      dark = !!state.dark;
      if (isMapbox) {
        // This is a public client token, never a server secret; do not log it.
        if (typeof state.mapboxToken !== 'string' || !state.mapboxToken.startsWith('pk.')) throw new Error('Public Mapbox token required');
        sdk = await loadSdk(true);
        sdk.accessToken = state.mapboxToken;
      } else sdk = await loadSdk(false);
      map = new sdk.Map({container: 'map', style: style(), center: state.center || [-89.6237, 20.9674], zoom: 15, pitch: state.threeDimensional === false ? 0 : 55, attributionControl: false});
      map.addControl(new sdk.AttributionControl({compact: false}), 'top-right');
      map.addControl(new sdk.NavigationControl({visualizePitch: true}), 'bottom-right');
      map.addControl(new sdk.ScaleControl({unit: 'metric'}), 'bottom-left');
      map.on('load', () => { status.hidden = true; apply(); });
      map.on('style.load', () => { status.hidden = true; routeFingerprint = ''; apply(); });
      map.on('dragstart', () => notify('explore'));
      map.on('zoomstart', e => { if (e.originalEvent) notify('explore'); });
      map.on('click', e => notify('pick', {latitude: e.lngLat.lat, longitude: e.lngLat.lng}));
      let reported = false;
      map.on('error', () => { if (!reported) { reported = true; showError(); } });
    } catch (_) { starting = false; showError(); }
  }

  function apply() {
    if (!map || !map.isStyleLoaded()) return;
    const pitch = state.threeDimensional === false ? 0 : 55;
    if (map.getPitch() !== pitch) map.easeTo({pitch, duration: state.reducedMotion ? 0 : 450});
    if (isMapbox) {
      map.setConfigProperty('basemap', 'lightPreset', dark ? 'night' : 'day');
    } else {
      // OSM footprints are geographic; missing heights use an explicitly disclosed visual estimate.
      const source = Object.keys(map.getStyle().sources).find(id => map.getSource(id).type === 'vector');
      if (source && !map.getLayer('nova-buildings')) {
        const label = map.getStyle().layers.find(l => l.type === 'symbol' && l.layout && l.layout['text-field']);
        map.addLayer({id: 'nova-buildings', type: 'fill-extrusion', source, 'source-layer': 'building', minzoom: 14, paint: {'fill-extrusion-color': dark ? '#414853' : '#d2d0c9', 'fill-extrusion-height': ['coalesce', ['get', 'render_height'], ['get', 'height'], 8], 'fill-extrusion-base': ['coalesce', ['get', 'render_min_height'], 0], 'fill-extrusion-opacity': .82}}, label?.id);
      }
      if (map.getLayer('nova-buildings')) map.setLayoutProperty('nova-buildings', 'visibility', pitch ? 'visible' : 'none');
    }
    const center = JSON.stringify(state.center);
    if (state.center && center !== centerFingerprint) {
      centerFingerprint = center;
      map.easeTo({center: state.center, zoom: 15, pitch, duration: state.reducedMotion ? 0 : 600});
    }
    const coordinates = state.route || [];
    if (state.selectedCenter && !coordinates.length) {
      if (!selection) { const el = document.createElement('div'); el.className = 'pin'; el.setAttribute('aria-label', 'Punto seleccionado'); selection = new sdk.Marker({element: el}).setLngLat(state.center).addTo(map); }
      else selection.setLngLat(state.center);
    } else if (selection) { selection.remove(); selection = null; }
    const fingerprint = JSON.stringify(coordinates);
    if (fingerprint === routeFingerprint) return;
    routeFingerprint = fingerprint;
    const data = coordinates.length > 1 ? {type: 'Feature', properties: {}, geometry: {type: 'LineString', coordinates}} : {type: 'FeatureCollection', features: []};
    if (map.getSource('nova-route')) map.getSource('nova-route').setData(data);
    else {
      map.addSource('nova-route', {type: 'geojson', data});
      const slot = isMapbox ? {slot: 'middle'} : {};
      map.addLayer({id: 'nova-route-outline', type: 'line', source: 'nova-route', ...slot, layout: {'line-cap': 'round', 'line-join': 'round'}, paint: {'line-color': dark ? '#071b49' : '#fff', 'line-width': 9}});
      map.addLayer({id: 'nova-route-line', type: 'line', source: 'nova-route', ...slot, layout: {'line-cap': 'round', 'line-join': 'round'}, paint: {'line-color': '#2563eb', 'line-width': 5}});
    }
    markers.forEach(marker => marker.remove()); markers = [];
    if (coordinates.length > 1) {
      [coordinates[0], coordinates.at(-1)].forEach((c, i) => { const el = document.createElement('div'); el.className = `pin${i ? ' end' : ''}`; el.setAttribute('aria-label', i ? 'Destino' : 'Origen'); markers.push(new sdk.Marker({element: el}).setLngLat(c).addTo(map)); });
      const bounds = coordinates.reduce((b, c) => b.extend(c), new sdk.LngLatBounds(coordinates[0], coordinates[0]));
      map.fitBounds(bounds, {padding: {top: 55, bottom: 75, left: 45, right: 65}, duration: state.reducedMotion ? 0 : 650, maxZoom: 16, pitch});
    }
  }

  window.addEventListener('message', event => {
    if (event.origin !== location.origin || event.source !== parent || typeof event.data !== 'string') return;
    try {
      const next = JSON.parse(event.data);
      if (next.source !== 'nova-app' || next.type !== 'state' || next.mapId !== mapId) return;
      state = next;
      if (!map) { void initialize(); return; }
      if (dark !== !!next.dark) { dark = !!next.dark; if (!isMapbox) map.setStyle(style()); else apply(); }
      else apply();
    } catch (_) { showError(); }
  });
  // Handshake precedes creation so no provider is contacted before configuration.
  notify('ready');
})();
