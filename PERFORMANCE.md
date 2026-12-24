# Rendimiento
No existen mediciones representativas ni promesas de 60/120 FPS en esta entrega. La escena demo usa CustomPainter; Mapbox usa su SDK nativo. No hay streams GPS continuos ni geolocalización en background. Ubicación actual es una petición con límite de 15 s.

Pendiente en dispositivos iOS/Android: medir arranque frío/caliente, memoria residente, frame time p50/p95/p99 al abrir panel y mover cámara, CPU/GPU, temperatura y consumo de batería. Usar Flutter DevTools profile y herramientas nativas. Comparar 2D/3D, tema, texto 200%, pérdida de red y dispositivos de menor capacidad antes de fijar presupuestos.

En localhost se usa MapLibre/WebGL en iframe para cartografía vectorial y edificios. El mapa puede tardar en cargar teselas/glyphs de proveedores públicos; no se interpreta ese tiempo como un benchmark. Se han verificado interacciones y renderizado visual, sin medición de FPS/memoria/GPU. No hay loop de GPS ni suscripción en background. Las sugerencias se debouncean550ms y el servidor aplica caché/límites. La API limita respuestas upstream y conserva datos con caducidad/retención finita.
