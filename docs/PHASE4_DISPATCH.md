# FASE 4 · Movilidad en tiempo real (sandbox) · 21 de diciembre de 2026

Bloque de fase 4 ejecutado sobre el trabajo previo de fases 0–3, sin sobrescribir ni eliminar archivos del usuario. Alcance: dispatch determinista, motor de tarifas, máquina de estados de viaje, WebSockets locales, seguimiento y viaje completo entre NOVA Rider y NOVA Driver **en el laboratorio local**. No hay pasajeros, conductores, cobros ni despacho reales.

## Funcionalidades implementadas

### Motor de tarifas (`services/api/src/pricing.ts`)
- Una sola función `computeFare` para cotizaciones y viajes: base, distancia, duración, categoría, ajuste de demanda, peajes, promociones, impuestos y comisión configurable.
- Cada partida se redondea a centavos MXN enteros y el desglose suma exactamente el importe. El cliente nunca envía importes.
- Comisión configurable (por defecto 15%) con `commissionMinor` y `netMinor` derivados; nunca se asume que una comisión sea viable.
- Reglas validadas al arrancar (`resolvePricing`), incluidas las nuevas opciones. `NOVA_PRICING_JSON` sigue permitiendo reemplazar las tasas.
- `driverEstimate` unifica el cálculo de rentabilidad del conductor que antes vivía dentro `DriverService`.
- Una promoción que dejaría el importe en cero se rechaza: el viaje nunca queda con cargo nulo.

### Dispatch (`services/api/src/trips/dispatch.ts`)
- Ranking determinista: distancia en línea recta cuando el conductor publica ubicación, penalización por viajes recientes (reparto equilibrado) y desempate estable por propietario.
- Haversine y ETA aproximada a 30 km/h fija: es una estimación del escenario, no tráfico real.
- Expansión progresiva de la **bolsa de candidatos**: cada oferta excluye a los conductores que ya rechazaron o dejaron vencer la suya. No se filtra por radio porque la app de conductor de prueba aún no publica GPS; se documenta el límite en lugar de inventar distancias.
- Solo recibe ofertas un conductor con expediente demo aprobado, vigente, conectado y con la misma categoría de vehículo que el viaje.

### Viajes y máquina de estados (`services/api/src/trips/trip.service.ts`)
- Estados del brief: `REQUESTED`, `SEARCHING_DRIVER`, `DRIVER_ASSIGNED`, `DRIVER_EN_ROUTE`, `DRIVER_ARRIVED`, `PASSENGER_VERIFIED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`, `EXPIRED`, `FAILED`.
- El servidor es la única autoridad: el cliente solo pide acciones y recibe el estado resultante. Las transiciones fuera de orden se rechazan con 409.
- Ofertas con vigencia de 30 s y búsqueda de 120 s; al vencer una oferta se ofrece al siguiente candidato. La oferta vencida no puede aceptarse.
- Aceptación atómica con `BEGIN IMMEDIATE`, actualización condicional y sobreseimiento de las demás ofertas. Un viaje activo por conductor y por pasajero.
- PIN de pasajero: cuatro dígitos derivados con HMAC de un secreto aleatorio guardado en la base local; no se guarda el PIN en texto plano. El pasajero lo ve, el conductor no. Verificación con comparación de tiempo constante y bloqueo tras 5 intentos (429).
- Al completar, se registra una ganancia sintética idempotente (`trip-<id>`) en el libro del conductor con el mismo motor de estimación; repetir la acción no duplica ingresos.
- Historial de eventos por viaje, retención local de 30 días y aislamiento por sesión: otro pasajero o conductor no puede leer ni actuar sobre el viaje (404).

### Tiempo real (`services/api/src/realtime/`)
- Hub en proceso con eventos numerados (`seq` monótono) e identificador único; el cliente deduplica por `seq` (protección contra replay/duplicados).
- Canal WebSocket `/realtime?session=…` autenticado por la misma sesión opaca local, con verificación de `Origin`, máximo 2 conexiones por propietario (la más antigua se cierra con código 4000), límite de 4 KB por mensaje, 20 mensajes/10 s (cierre 4008), control de backpressure (cierre 4009) y solo `ping` como mensaje entendido.
- **El WebSocket no modifica estados.** Las acciones siguen siendo REST autorizado; el canal solo empuja eventos. Al reconectar, la UI vuelve a consultar el estado por REST para recuperar lo perdido.
- Redis/BullMQ no se usan: un solo proceso local no lo necesita. Queda como paso de producción.

### Aplicaciones Flutter
- `trip_api.dart`: gateway tipado de viajes (pasajero y conductor).
- `realtime_client.dart`: cliente WS con reconexión exponencial, backoff con tope, deduplicación por secuencia y ping periódico.
- `trip_screen.dart`: viaje del pasajero con estado, conductor, PIN, trayecto, importe, cancelación, historial, sondeo de respaldo y realtime cuando se inyecta.
- `driver_trips_panel.dart`: ofertas con pago ofrecido, recogida/ETA, combustible, desgaste, costos, ganancia estimada por km/hora, expiración, aceptar/rechazar y control del viaje activo (en ruta, llegué, PIN, iniciar, completar).
- El panel del conductor se inyecta desde `DriverEntry`; así las pruebas del `DriverScreen` no abren red real.
- Desde la confirmación de reserva se puede crear el viaje de prueba con la cotización vigente.

## Archivos creados

- `services/api/src/trips/{types,dispatch,trip.service,trips.controller,trips.module}.ts`
- `services/api/src/realtime/{realtime.hub,realtime.gateway}.ts`
- `services/api/src/booking/booking.module.ts`
- `services/api/test/{pricing,trips}.test.ts`
- `apps/rider_mobile/lib/features/trips/{trip_api,realtime_client,trip_screen,driver_trips_panel}.dart`
- `apps/rider_mobile/test/trips_test.dart`
- `docs/PHASE4_DISPATCH.md`

## Archivos modificados

- `services/api/src/pricing.ts`, `booking.service.ts`, `types.ts`
- `services/api/src/driver/{driver.service,types,driver.module}.ts`
- `services/api/src/{app,main,openapi}.ts`
- `services/api/package.json`, `pnpm-lock.yaml` (`ws`, `@types/ws`)
- `.env.example` (`NOVA_DRIVER_DB_PATH`, `NOVA_TRIPS_DB_PATH`)
- `apps/rider_mobile/{pubspec.yaml,pubspec.lock}` (`web_socket_channel`)
- `apps/rider_mobile/lib/main.dart`
- `apps/rider_mobile/lib/features/booking/{booking_api,booking_screen}.dart`
- `apps/rider_mobile/lib/features/driver/driver_screen.dart`
- `README.md`, `ROADMAP.md`, `TESTING.md`, `ARCHITECTURE.md`, `services/api/README.md`, `docs/FILE_MANIFEST.txt`

## Decisiones arquitectónicas

1. **REST autoritativo + WebSocket de solo eventos.** Evita duplicar reglas de autorización y mantiene el estado crítico en el servidor.
2. **Un servicio de viajes por proceso con SQLite WAL.** La serialización de Node y `BEGIN IMMEDIATE` bastan en el laboratorio; PostgreSQL/PostGIS y bloqueo optimista distribuido quedan para producción.
3. **Hub en memoria.** Sin Redis hasta que haya más de un proceso; no se presenta como sistema distribuido.
4. **Descubrimiento por sesión opaca.** El conductor y el pasajero comparten la partición `sha256(x-nova-session)`; no hay identidad de producción ni JWT.
5. **PIN derivado, no almacenado.** Se puede recalcular para el pasajero sin guardar el secreto en claro, y el conductor nunca lo recibe.
6. **Categoría exacta** entre viaje y vehículo: no se ofrecen categorías sin conductor elegible.
7. **Ganancias del conductor por el mismo motor de tarifas.** La comisión del escenario se aplica al importe del viaje y el resultado queda etiquetado como sintético.

## Comandos ejecutados y resultados reales

| Comando | Resultado |
| --- | --- |
| `npm --prefix services/api test` | **34 pruebas aprobadas, 0 fallos** (24 previas + 4 de tarifas + 6 de viajes/dispatch/realtime) |
| `cd apps/rider_mobile && ../../scripts/flutter.sh test` | **40 aprobadas, 1 omitida** (guard de producción, ejecutado aparte) |
| `flutter test --dart-define=APP_ENV=production --dart-define=DEMO_MODE=true test/config_guard_test.dart` | **1 aprobada** |
| `../../scripts/flutter.sh analyze` | `No issues found!` |
| `npm run test:maps` | 4 aprobadas (puente cartográfico, sin cambios) |
| `flutter build web --debug --no-wasm-dry-run … -o <temp>` | `✓ Built` (27.0 s) |

No se ejecutó Android ni un dispositivo físico en este bloque. La integración iOS nativa de Mapbox ya verificada no se repitió.

## Pruebas añadidas

- **API tarifas:** desglose que suma el total, comisión desde reglas, demanda/peaje/promoción explícitos, promoción total rechazada, validaciones de reglas y métricas, estimación del conductor.
- **API viajes:** solicitud y oferta al conductor rankeado, aceptación, transiciones fuera de orden, PIN incorrecto/correcto, ganancia registrada una sola vez, rechazo que pasa al siguiente, expiración de oferta y de búsqueda, aislamiento por propietario, cancelación, ranking determinista (distancia, equilibrio, estabilidad, sin ubicación).
- **API realtime:** entrega de eventos con secuencia creciente, ping, mensajes desconocidos ignorados, aislamiento entre propietarios, límite de conexiones duplicadas, límite de mensajes, rechazo de origen ajeno y de sesión inválida.
- **Flutter:** pantalla de viaje con PIN y refresco por sondeo, cancelación por API, panel del conductor con aceptación y verificación de PIN, deduplicación de eventos realtime y reconexión con backoff.

## Errores encontrados y corregidos

- Tipado de `RawData` de `ws` al medir bytes de mensajes: se normaliza a `byteLength`.
- Conversión de filas SQLite al tipo de ofertas: se corrigió el cast tipado.
- Prueba de widget con lista perezosa: el botón de cancelar no se construía; se usa una superficie alta de prueba.
- El refresco del panel por temporizador era frágil en pruebas: se prueba mediante el botón accesible de actualizar.

## Limitaciones reales

- SQLite local, no PostgreSQL/PostGIS; el esquema no es el definitivo de producción.
- Sin JWT, refresh tokens ni RBAC: `x-nova-session` es una partición local, no autenticación de producción.
- Sin GPS del conductor ni tráfico real: la distancia de recogida solo existe si un conductor publica ubicación; la app de prueba no la envía. El ranking usa entonces reparto equilibrado.
- Sin chat, compartir viaje, botón de emergencia ni llamadas; pertenecen a fases 5–7.
- El bloqueo de PIN no cancela el viaje automáticamente; el pasajero puede cancelar.
- El flujo de viajes no se ejecutó de punta a punta en Chrome en este bloque: la evidencia es API real con HTTP/WS y pruebas de widgets Flutter. La verificación iOS nativa de Mapbox es del bloque anterior.
- Android no se compiló (falta cmdline-tools).
- Sin Redis, sin métricas de rendimiento y sin prueba de carga.

## Integraciones pendientes y credenciales

- Stripe sandbox, Apple Pay y Google Pay (fase 5) con claves de prueba.
- Identidad real (SMS/OTP, Apple, Google) y JWT/RBAC.
- Redis para realtime multi-proceso y colas.
- PostgreSQL/PostGIS y migraciones Prisma.
- Mapbox Navigation SDK y voz (fase 6).
- Dispositivo físico iOS/Android, Maestro/Playwright y CI en GitHub.

## Siguientes pasos

1. Revisión del usuario del flujo Rider ↔ Driver en el navegador local y el simulador.
2. Fase 5: pagos sandbox, ledger auditable, NOVA Balance y liquidaciones, sin cobros reales ni credenciales de producción.
3. Cuando existan credenciales: Stripe de prueba, auth real, Postgres/Redis y despliegue.
