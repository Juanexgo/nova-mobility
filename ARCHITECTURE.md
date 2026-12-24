# Arquitectura

## Alcance actual

Un monorepo con NOVA Rider y un paquete de diseño compartido. No se crean módulos vacíos de Driver, Admin, Business, pagos o microservicios. El futuro backend será un monolito modular NestJS con PostgreSQL/PostGIS; actualmente solo se define su contrato de integración.

```mermaid
flowchart LR
  UI[Flutter: pantallas y GoRouter] --> State[Estado de autenticación: Riverpod]
  State --> Session[Almacenamiento de sesión]
  UI --> Map[Adaptador cartográfico]
  Map --> SDK[Mapbox SDK oficial]
  Map --> Demo[Ilustración explícita de desarrollo]
  UI --> Design[Paquete de diseño compartido]
```

El dominio de identidad debe permanecer desacoplado del proveedor. La sesión demo no equivale a un token verificable por un servidor. Producción falla cerrada mientras falten un proveedor real y su integración. El cliente no puede convertirse en fuente de verdad para identidad, tarifas, pagos o estados críticos.

## Autenticación: evaluación inicial

| Opción | Integración y responsabilidad | Evaluación |
| --- | --- | --- |
| Firebase Authentication | SDK Flutter; teléfono y proveedores federados; exige configuración de plataformas y proyecto | Primera candidata para prueba técnica: reduce infraestructura de identidad propia. Deben evaluarse residencia, consentimiento, cuotas y costos SMS para México. |
| Auth0 | Servicio de identidad y flujos passwordless; SMS y conexiones de identidad | Alternativa para gobierno de identidad más centralizado. Validar experiencia Flutter, plan, proveedor SMS, límites y costos. |
| Twilio Verify | Verificación de teléfono y controles de abuso | Complemento de verificación, no reemplazo completo de sesiones, autorización y proveedores federados. Implica más responsabilidad de backend. |

No se ha contratado ni activado ningún proveedor. La selección comercial definitiva queda pendiente de prueba en dispositivos, revisión de privacidad y presupuesto autorizado. Fuentes oficiales: [Firebase Flutter](https://firebase.google.com/docs/auth/flutter/phone-auth), [Firebase Auth](https://firebase.google.com/docs/auth/flutter/start), [Auth0 passwordless](https://auth0.com/features/passwordless), [Twilio límites](https://www.twilio.com/docs/verify/api/rate-limits-and-timeouts). Los límites y precios deben consultarse al contratar; no se asume gratuidad.

## Integraciones siguientes

El backend verificará credenciales del proveedor; emitirá sesiones cortas y refresh tokens con rotación, detección de reutilización y revocación. La app conservará secretos en almacenamiento seguro del sistema. El contrato OpenAPI es una propuesta pendiente de implementación, pruebas y generación de clientes.

Mapbox Standard se integra mediante SDK oficial. No se inventan capacidades de navegación: los SDK Navigation nativos y sus puentes tipados pertenecen a una fase posterior. La cartografía exige atribución y cumplimiento de condiciones de cache y almacenamiento. Fuentes: [instalación Flutter](https://docs.mapbox.com/flutter/maps/guides/install/), [guías Mapbox](https://docs.mapbox.com/flutter/maps/guides/).

La ubicación del pasajero se solicita en contexto y solo en primer plano. Denegar permiso conserva una vía manual. No se incorporan historiales GPS ni telemetría de ubicación precisa en esta fase.

## Implementación integrada
`map_engine` es un paquete compartible adicional, con MapEngine como frontera sin tipos Mapbox. El adaptador nativo está fijado a 2.31.3 y no ofrece mapas web; el navegador valida UI mediante una ilustración explícita. Esta decisión reutiliza el SDK local comprobado y posterga migración de SDK hasta medir y compilar móvil.

Riverpod mantiene auth/tema; GoRouter restringe acceso Home/ubicación sin sesión. FlutterSecureStorage aloja únicamente la sesión demo local. El reloj y SessionStore se inyectan para verificar caducidad sin esperas ni dependencia de plataforma. La app revisa vigencia al reanudarse, además del temporizador activo.

Prisma, Redis, Drift y clientes generados no se agregan hasta que exista un dominio/servidor que los necesite. No hay módulos vacíos de infraestructura.

## Actualización: laboratorio web de fase2
El usuario autorizó fase2 y validación en localhost. services/api implementa NestJS con SQLite integrado en Node24 para persistencia local sin Docker/Postgres. El contrato activo está en GET/openapi.json; docs/api/openapi.yaml anterior conserva la propuesta de identidad futura, no debe confundirse con endpoints operativos.

Las cotizaciones se calculan en servidor a partir de rutas emitidas y pertenecientes a la sesión local. Importe MXN entero, versión de reglas, TTL e idempotencia. Reservas y cancelaciones son sandbox; no hay conductor ni captura de pago. API usa transacciones/constraints para evitar doble consumo de quote.

Web usa MapLibre/OpenFreeMap con adaptador iframe del mismo origen. Photon aporta búsquedas y OSRM las rutas, sin tráfico. Los datos demo son una elección explícita y no un fallback oculto. Producción seguirá requiriendo identidad real, autorización y PostgreSQL/PostGIS; la clave de partición local no se presenta como token de autenticación.

## Actualización: fase 4 (tiempo real sandbox)

`services/api` incorpora el motor de tarifas compartido (`pricing.ts`), el dispatch determinista (`trips/dispatch.ts`), la máquina de estados de viajes (`trips/trip.service.ts`) y un hub de eventos en proceso servido por WebSocket (`realtime/`). El canal WS es de solo notificaciones: las acciones siguen siendo REST y el servidor es la única autoridad del estado, del PIN y de la comisión.

Cada dominio conserva su SQLite local (reservas, conductor, viajes) con WAL. En un solo proceso Node la serialización y `BEGIN IMMEDIATE` bastan para la asignación atómica; PostgreSQL/PostGIS y un broker (Redis) son el paso de producción, no una capacidad ya implementada. La sesión opaca local particiona datos pero no autentica personas.

## Actualización: fase 5 (pagos sandbox)

`payments/` añade un ciclo de pago local y un ledger de doble partida en SQLite. El importe lo fija el viaje del servidor; la captura solo procede de un viaje completado y es idempotente por referencia contable. NOVA Balance consulta el saldo del conductor y permite liquidaciones sandbox sin cuenta bancaria ni transferencia. No hay procesador de tarjetas: Stripe, Apple Pay, Google Pay y webhooks firmados quedan pendientes de credenciales y se documentan como tales.

## Actualización: fase 6 (navegación)

`packages/mobile/navigation_engine` es un núcleo Dart puro y desacoplado del proveedor cartográfico: geometría, snapping a la ruta, progreso, instrucciones giro a giro, cámara y un filtro de Kalman cuya mejora se mide en pruebas. La app del conductor lo usa para una simulación explícita sobre la geometría del viaje. El Mapbox Navigation SDK, la voz nativa, el offline y el GPS real no están integrados y se reportan como pendientes.

## Actualización: fase 7 (seguridad y administración)

`services/api/src/safety/` añade incidencias vinculadas a viajes, tickets de soporte y un registro de auditoría en SQLite. El acceso administrativo es una clave local única (`x-nova-admin`) con comparación en tiempo constante y fallo cerrado, no RBAC ni identidad de producción. La app Rider incluye la pantalla de seguridad/soporte y una consola admin de laboratorio; además, `apps/admin_web` implementa NOVA Admin en Next.js 16 + Tailwind contra los endpoints `/admin` (solo lectura agregada + acciones de incidencias/tickets). El acceso sigue siendo una clave local única, no RBAC. El registro consolidado de pendientes vive en `docs/PENDING_INTEGRATIONS.md`.

## Actualización: fases 8/9 (nativo y producción)

No se añadieron capacidades nativas (Live Activity, Dynamic Island, notificaciones Android, CarPlay/Android Auto). Para producción se añadió observabilidad mínima: middleware de request ID, log JSON de acceso sin datos privados y `/metrics` Prometheus en memoria con etiquetas limitadas a método y estado. Las copias de seguridad usan la API online de SQLite con verificación de integridad. La configuración de contenedores está validada pero no ejecutada (sin daemon), y Postgres/Redis siguen sin estar conectados.
