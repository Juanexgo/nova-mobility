# NOVA Rider · fases1/2 en localhost

> **Actualización 21 dic 2026:** documento histórico del 16 dic. La verificación vigente (Mapbox Standard real en web e iOS simulador, fallback sin token, accesibilidad web y splash/icono iOS) está en [`PHASE_0_1_VERIFICATION.md`](PHASE_0_1_VERIFICATION.md).

Actualización16diciembre2026. El usuario autorizó continuar la fase2 y cambió la validación a navegador, sin celulares.

## Entregado para el laboratorio web
- Welcome, registro passwordless demo, países MX/US/ES, OTP/autocompletado/pegado, contadores/errores, persistencia/caducidad/cierre de sesión.
- Perfil editable con ID aleatorio persistente; migración de perfiles anteriores. Tema claro/oscuro/sistema guardado por navegador.
- Mapa geográfico OpenFreeMap/MapLibre con edificios3D donde haya datos OSM, perspectiva2D/3D, cámara/recentrado, controles, selección manual por clic, atribución y recuperación visible de errores. Alturas sin atributo cartográfico usan estimación visual; no son mediciones.
- Iconos/splash y fuentes locales mantenidos. Galería visual y pruebas de texto200%.
- Búsqueda con autocompletado Photon, origen/destino, POI, recientes/favoritos Casa/Trabajo por sesión, selección en mapa/coordenadas, hasta3paradas, fecha/hora5min–30días, puerta/entrada y preferencias.
- Ruta vial OSRM con distancia/duración, alternativas cuando el proveedor las devuelve, visualización3D y estado de red. Sin tráfico en tiempo real ni tiempo de recogida inventado.
- Categorías sandbox Go/Comfort/XL con representación, capacidad y precio. Black/Electric/Pet quedan no disponibles; ninguna se ofrece como conductor real elegible.
- Cotización de servidor: moneda MXN, unidades mínimas enteras, desglose, reglas versionadas y TTL120s; cliente no determina importe.
- Confirmación local sandbox con método efectivo/tarjeta de prueba sin datos bancarios, programación/notas, idempotencia, persistencia SQLite, actividad y cancelación0sin cobro. No hay búsqueda/asignación de conductor, viajeactivo ni dispatch (fases posteriores).

## Arquitectura
Flutter → Dio → API NestJS127.0.0.1:8788 → Photon/OSRM para datos reales o fixtures explícitos demo. API mantiene SQLite local y controles de pertenencia/idempotencia/retención. El monolito modular del laboratorio no reemplaza la arquitectura futura PostgreSQL/PostGIS.

MapEngine separa el contrato de cámara/ruta del proveedor. Para navegador se usa un iframe local con MapLibre5.18.0, código/vendor y licencia incluidos; comunicación postMessage solo mismo origen y ventana esperada. PointerInterceptor evita que el iframe capture clics de paneles Flutter. Adaptador Mapbox oficial previo conservado para el futuro; no se intenta móvil en este bloque.

Servicios públicos externos no tienen SLA. Fallos live se muestran y permiten reintento; no se sustituyen silenciosamente por datos demo. El modo demo de búsqueda/rutas se activa explícitamente. Incluso en ese modo, el mapa base requiere conexión.

## Privacidad y seguridad
La identidad es demo y no autenticación de producción. `x-nova-session` es clave opaca local, sin acceso público: API en loopback, CORS limitado y rechazo de production. Perfil en FlutterSecureStorage del navegador; destinos recientes/favoritos se almacenan en preferencias por sesión. No se envía identidad a geocodificación/rutas. No se incluyen tokens, CVV, tarjetas ni pagos.

SQLite retiene reservas7días después de creación/fecha programada; se purga al iniciar, listar y cada minuto. Quotes/rutas transitorias caducan; las relacionadas con una reserva siguen su retención. Véase services/api/README.md y docs/PHASE2_REVIEW.md.

## No equivalente a producción
Apple/Google/SMS real, verificación de identidad, JWT/refreshrotation/revocación servidor, términos/privacidad comerciales, MapboxStandard con token, auditoría, benchmark, infraestructura y builds firmadas no se declaran completados. Requieren proveedores/credenciales y otro alcance. Los recursos nativos del bloque anterior se conservan sin nuevas pruebas móviles, según instrucción del usuario.

## Pruebas y resultado
Ver docs/LOCALHOST_TEST_REPORT.md para resultados finales del bloque. La CI preparada no se ejecutó en GitHub. El código fuente real y los tests se encuentran en apps/rider_mobile, packages/mobile y services/api.
