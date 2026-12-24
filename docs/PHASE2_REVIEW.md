# Revisión técnica de NOVA Rider para localhost

> **Actualización 21 dic 2026:** este documento es el reporte histórico del bloque del 16 dic. La verificación posterior (Mapbox Standard real en web e iOS simulador, fallback MapLibre/OpenFreeMap, auditoría de accesibilidad web y splash/icono en simulador iOS) está en [`PHASE_0_1_VERIFICATION.md`](PHASE_0_1_VERIFICATION.md).

Fecha: 16 diciembre 2026 · America/Merida. Alcance actualizado por el usuario: completar experiencia de fase 1 para navegador, desarrollar fase 2 y probar en localhost; no se solicitan pruebas en celulares en este bloque.

## Alcance y fronteras

La interfaz Flutter se sirve en `http://127.0.0.1:8787`; la API NestJS escucha únicamente en `127.0.0.1:8788`. El cliente usa un identificador sandbox persistente y opaco, sin derivarlo del teléfono. Este identificador separa registros locales; no acredita identidad, no es JWT y no sustituye autenticación de producción.

La fase 2 conecta origen/destino → ruta → categorías/cotización → confirmación persistida → actividad/cancelación. Las reservas se etiquetan `CONFIRMED_SANDBOX`; no solicitan conductores, garantizan disponibilidad, despachan viajes ni cobran. No se simulan conductores asignados, pagos, GPS de terceros o tráfico en tiempo real.

Los mapas web y proveedores geográficos requieren conexión a Internet aunque la interfaz y el servidor sean localhost. El adaptador web utiliza MapLibre/OpenFreeMap/OSM; no debe presentarse como Mapbox Standard verificado en navegador. Photon consulta lugares y OSRM calcula rutas por calles en modo `live`. El modo `demo`, seleccionado expresamente, utiliza puntos y líneas sintéticos identificados. Un error del proveedor real no activa demo silenciosamente.

## Fase 1 ampliada para web

- El flujo de teléfono soporta México +52, Estados Unidos +1 y España +34 mediante validación estructural por país; OTP demo sigue visible y no envía SMS.
- Las sesiones anteriores reciben un ID aleatorio al restaurarse una vez. El ID persiste entre recargas y no cambia al editar nombre/apellidos.
- `AccountPanel` permite editar perfil, cambiar tema y cerrar sesión. El perfil solo cambia después de guardarse; errores conservan la versión anterior. La edición mantiene la caducidad original.
- La demo permanece bloqueada en `production` y compilaciones release. Apple/Google/SMS reales siguen requiriendo integración y credenciales; no se declaran completados por el modo demo.
- La validación nativa de icono/splash, permisos SO, Mapbox móvil, keychain/keystore y rendimiento en dispositivos queda fuera de esta petición de pruebas en navegador. Se conserva como validación futura para distribución móvil.

## Revisión de backend

Se inspeccionaron `booking.service.ts`, `providers.ts`, `app.ts`, `pricing.ts`, `types.ts` y las pruebas del servicio. El revisor no modificó código del backend; comunicó los hallazgos al agente responsable, que incorporó las correcciones.

| Punto revisado | Evidencia en el código final revisado |
| --- | --- |
| Propiedad de recursos | Rutas, cotizaciones y reservas incorporan propietario derivado del ID local mediante SHA-256. Las consultas combinan ID + propietario. Cancelación también filtra propietario. |
| SQL | Valores pasados con parámetros preparados; selección de nombre de tabla restringida a unión interna literal, no datos de petición. FK activadas. |
| Importe autoritativo | El servidor recupera distancia/duración de ruta almacenada. Ignora importes/distancias enviados por cliente. Aplica reglas versionadas en unidades mínimas MXN y verifica entero seguro positivo. |
| Caducidad | Ruta utilizable para cotizar durante 10 minutos; cotización durante 2 minutos. El cliente no decide la vigencia. |
| Unicidad | Restricciones `UNIQUE(quote_id)` y `UNIQUE(owner,idempotency_key)`; confirmación dentro de `BEGIN IMMEDIATE` con commit/rollback. |
| Idempotencia | Reintento exacto de la misma clave devuelve la reserva previa, incluso después de vencer la cotización. Cambiar cotización o campos de solicitud con la misma clave produce conflicto. |
| Validación | Categorías permitidas, notas acotadas, máximo tres paradas, coordenadas limitadas al área de Mérida y programación entre cinco minutos y treinta días. |
| Proveedores | Timeout de diez segundos, limitación global de consultas externas, caché limitada, solicitudes concurrentes idénticas agrupadas y lectura de respuesta con límite de dos MB durante streaming. |
| Geometría externa | Distancia y duración finitas y acotadas; LineString con 2–10.000 puntos, coordenadas finitas dentro de rangos geográficos. |
| Retención | Limpieza FK-aware de reservas vencidas y cotizaciones/rutas vencidas sin referencias. Se ejecuta al iniciar y al listar actividad; las reservas vencen a siete días. Es limpieza oportunista, no un cron de borrado continuo. |
| Red/entorno | API enlazada a loopback, CORS limitado a los dos orígenes localhost previstos y arranque rechazado si NODE_ENV o APP_ENV es production. |

## Hallazgos y correcciones observadas

1. El primer código asignaba `expires` a reservas pero no eliminaba registros; las rutas podían retener coordenadas indefinidamente. Se incorporó limpieza de reservas → cotizaciones → rutas respetando referencias.
2. La primera comparación de idempotencia verificaba solo cotización. Se añadió fingerprint de los campos de reserva para rechazar cambios de destino, programación, notas y método con la misma clave.
3. La respuesta OSRM no validaba completamente los puntos de geometría ni acotaba duración. Ahora valida ambos y verifica el rango monetario antes de guardar cotización.
4. El límite de dos MB se comprobaba después de leer toda la respuesta. Ahora se corta el stream al exceder el límite.

El código incorpora pruebas de regresión para esos cuatro puntos. El agente backend informó 12 pruebas aprobadas, incluida una prueba HTTP con seis confirmaciones concurrentes y una sola reserva; este revisor inspeccionó el código de las pruebas, pero no repitió esa suite para evitar ejecución duplicada durante integración.

## Comprobaciones localhost realizadas por el revisor

- `GET /health`: HTTP 200, `environment=local-sandbox`, `realDispatch=false`, `realPayments=false`.
- `GET /bookings` con ID sandbox nuevo: HTTP 200 y lista vacía.
- `GET /bookings` con identificador demasiado corto: HTTP 401.

No se crearon reservas de revisión adicionales ni se enviaron consultas cartográficas externas desde esta comprobación. El primer sondeo anterior al arranque obtuvo conexión rechazada; tras iniciar el servidor los tres controles anteriores respondieron correctamente.

## Pruebas de autenticación/cuenta realizadas

- 13 pruebas auth/perfil aprobadas: ocho previas y cinco nuevas para países, reenvío internacional, ID persistente, migración, edición/fallo de almacenamiento y diálogo/cierre de cuenta.
- Prueba de guard `production` ejecutada por separado: una aprobada con `DEMO_MODE=true` solicitado.
- Análisis focalizado de autenticación/cuenta y sus pruebas: sin incidencias.

El flujo visual completo y los resultados integrados de búsqueda/rutas/reserva se registran en el informe del agente principal. Este documento no declara E2E del navegador a partir de pruebas unitarias.

## Límites que deben conservarse visibles

No hay autenticación de servidor de producción, disponibilidad de conductores, ETA de recogida real, tráfico en tiempo real, pagos/promociones operativas ni cumplimiento regulatorio verificado. La tarifa es configuración de pruebas, no un precio comercial autorizado. Los proveedores públicos no tienen SLA para esta aplicación; fallos o límites deben mostrarse y permitir reintento o cambio explícito al escenario demo.

Cerrar sesión elimina el perfil local, no las reservas sandbox existentes del servidor. Los favoritos/recientes son preferencias del navegador y deben tratarse como datos locales. La revisión aquí descrita es control de corrección del bloque de desarrollo, no auditoría de seguridad ni autorización para exponer esta API a Internet.

## Integración web adicional
La comprobación manual encontró captura de clics por iframe. Se añadieron PointerInterceptor a superficies y paneles. La primera recompilación incremental conservó un web_plugin_registrant obsoleto que no registraba pointer_interceptor_web ni shared_preferences_web, pese a pub get correcto. Se invalida únicamente .dart_tool/flutter_build generado y se reconstruye; la revisión final debe comprobar registración real y clics/recientes en navegador. No se edita el código generado a mano.

El rebuild limpio regeneró correctamente PointerInterceptorWeb/SharedPreferencesPlugin y el click Buscar destino abrió el planificador en navegador. Se encontró también Random.nextInt(1<<32) incompatible con JavaScript: se cambió a16bytes seguros, con la preparación dentro de try/finally. Las pruebas VM no habían detectado esa diferencia; la comprobación manual web sí.

Cierre manual: reserva local confirmada en navegador y comprobada en Actividad tras recarga; corrección JavaScript y registro de plugins verificados en ejecución real.
