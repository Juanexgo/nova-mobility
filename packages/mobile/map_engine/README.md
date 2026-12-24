# NOVA Maps · cámara y rutas compartidas
`MapEngine` expone perspectiva, recentrado, ruta y limpieza sin tipos de proveedor. `GeoCoordinate` contiene latitud/longitud; `NovaMapController` es Listenable.

Navegador: MapLibre5.18.0/OpenFreeMap real mediante iframe local. Controla cámara2D/3D, rutaGeoJSON, marcadores, selección manual, tema y atribución. Mensajes postMessage restringidos a mismo origen/ventana; listeners se liberan al desmontar. El código y licencia JS están incluidos en web/vendor; estilos/teselas requieren internet. Las alturas sin atributo son estimaciones visuales, no datos verificados de edificios.

El embed requiere copiar los archivos web/maps y web/vendor de Rider si se reutiliza desde otra app web. Los paneles Flutter superpuestos se envuelven en PointerInterceptor para evitar que el iframe capture sus clics.

Nativo conservado: Mapbox oficial2.31.3/Standard con token público MAPBOX_ACCESS_TOKEN; centro inicial Mérida20.9674,-89.6237 no equivale a ubicación actual del usuario. No se hacen nuevas compilaciones/pruebas móviles en este bloque. Sin token nativo: ilustración demo solo debug/development. Native setRoute dibuja únicamente en web en esta entrega; no se afirma integración de ruta nativa completa.

No hay conductores falsos, navegación giro a giro, recursos offline ni tráfico incorporado. Los errores de proveedor son visibles. No se oculta atribución.
