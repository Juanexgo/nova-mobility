# NOVA API · local sandbox

Monolito modular NestJS/TypeScript para fase2 en localhost. **No es un servicio de movilidad operativo:** registra solicitudes de prueba; no busca conductores, no garantiza oferta, no cobra y no despacha viajes.

## Ejecutar

Node24+ y pnpm local ya disponibles. No Docker ni servicios comerciales.

```sh
cd services/api
pnpm install --ignore-workspace --ignore-scripts
npm test
npm run dev
```

`npm run dev` compila TypeScript y arranca `127.0.0.1:8788`. `npm start` usa la compilación existente. No usa tsx/esbuild ni scripts de instalación. SQLite built-in Node24 emite aviso experimental; datos locales en `work/nova.sqlite`, excluidos del repositorio. No se afirma equivalencia de SQLite con PostgreSQL/PostGIS de producción.

Variables opcionales: `NOVA_API_PORT`, `NOVA_DB_PATH`, `NOVA_PRICING_JSON`. `APP_ENV=production` y `NODE_ENV=production` bloquean el arranque. La API escucha exclusivamente loopback. CORS y middleware rechazan Origin diferente a `http://127.0.0.1:8787`, `http://localhost:8787`, `http://127.0.0.1:3000` o `http://localhost:3000` (la última pareja es la consola Admin). No se publica servidor.

## Identidad local

Cada petición de negocio lleva `x-nova-session`, identificador opaco aleatorio16–128 caracteres alfanuméricos/guion/underscore. Se guarda su SHA256 para particionar registros; **no autentica una persona y no sustituye JWT o verificación de proveedor**. No usar teléfonos, correos ni tokens reales como identificador. La API requiere implementación de identidad/autorización de producción antes de cualquier exposición externa. Límite local120 solicitudes/minuto por identificador; no es defensa de producción contra abuso distribuido.

## Contrato

`GET /openapi.json` describe las rutas. Errores siguen Nest `{statusCode,message,error}` (middleware puede omitir error). Toda fecha ISO UTC y dinero MXN en centavos enteros.

- `GET /health`: `{status:'ok',environment:'local-sandbox',realDispatch:false,realPayments:false,...}`.
- `GET /metrics`: métricas Prometheus en memoria (conteo por método/estado, suma y conteo de duración, uptime). Cada respuesta lleva `x-request-id`; el log de acceso JSON solo incluye método, ruta sin query, estado, duración y request ID. `NOVA_ACCESS_LOG=off` lo desactiva.
- `GET /places?q=...&mode=live|demo`: `{places:[{id,name,address,latitude,longitude,source}],mode}`. Consulta2–120 caracteres, área de Mérida. Live predeterminado; demo requiere elección explícita.
- `GET /routes?originLat=&originLng=&destinationLat=&destinationLng=&mode=...&stops=...`: `{routes:[{id,distanceMeters,durationSeconds,geometry:{type:'LineString',coordinates:[[lng,lat],...]},source,synthetic}],mode}`. `stops` JSON opcional de hasta3 `{latitude,longitude}`. Rutas persistidas10min y ligadas a sesión. Bbox inicial lat20.7–21.3/lng-90–-89.2. OSRM acepta hasta3 alternativas; no se inventa una alternativa cuando el proveedor devuelve una sola.
- `POST /quotes` `{routeId,category:'nova'|'comfort'|'xl'}`: cotización con `id,routeId,category,currency,amountMinor,breakdown:{baseMinor,distanceMinor,timeMinor,taxMinor},expiresAt,pricingVersion,mode,distanceMeters,durationSeconds`. Vigencia120s. Distancia/tiempo/precio del cliente ignorados; se usan ruta y reglas del servidor. No hay vehículos disponibles reales: las categorías son opciones de prueba; Green/Accessible no se inventan.
- `POST /bookings` `{quoteId,idempotencyKey,originLabel,destinationLabel,scheduledAt?,stopLabels?,entranceNote?,preferences?,paymentMethod?}`: solicitud persistida `CONFIRMED_SANDBOX`, `sandbox:true`, quote/ruta/itinerario, notas y fechas. Etiquetas máx160; notas/preferencias200; hasta3 etiquetas de parada. `paymentMethod` solo `cash|test_card`, referencia de prueba sin capturar tarjetas. Programación entre5min y30días; no se programa un dispatch real.
- `GET /bookings`: `{bookings:[...]}` de esa sesión, retención7días después de creación o fecha programada.
- `POST /bookings/:id/cancel {}`: `CANCELLED_SANDBOX`, comisión de cancelación0. No implica reembolso real.

### Viajes de prueba (fase 4)

- `POST /trips` `{quoteId,originLabel,destinationLabel,stops?}`: crea un viaje sandbox desde una cotización vigente y propia. El importe y la comisión salen del motor de tarifas del servidor. Oferta el viaje a un conductor de prueba conectado con expediente aprobado.
- `GET /trips`: viajes del pasajero de esta sesión. `GET /trips/{id}`: vista del pasajero o del conductor asignado; el PIN solo se devuelve al pasajero.
- `GET /trips/driver`: ofertas pendientes con estimación de costos y viaje activo del conductor. Nunca incluye el PIN.
- `POST /trips/{id}/driver-decision` `{decision:accept|reject}`: acepta o rechaza la oferta vigente. La aceptación es atómica y las ofertas vencen a los 30 s.
- `POST /trips/{id}/driver-state` `{action:enroute|arrived|verify|start|complete,pin?}`: transiciones autoritativas. `verify` exige el PIN del pasajero y bloquea tras 5 intentos.
- `POST /trips/{id}/cancel`: cancelación del pasajero antes de iniciar.
- `ws://127.0.0.1:8788/realtime?session=...`: solo eventos (`trip.offer`, `trip.assigned`, `trip.status`, …) con secuencia monótona; el cliente reconecta y consulta REST. Sin acciones por WebSocket.

### Pagos sandbox y Balance (fase 5)

- `POST /payments` `{tripId,method:cash|test_card}`: crea el único pago sandbox del viaje. Importe, comisión e impuesto salen del servidor. `test_card` queda `AUTHORIZED`; efectivo, `PAYMENT_PENDING`.
- `GET /payments`, `GET /payments/{id}`: pagos de la sesión.
- `POST /payments/{id}/capture`: solo si el viaje está completado; publica un asiento de doble partida idempotente y acredita el neto al conductor.
- `POST /payments/{id}/cancel`, `POST /payments/{id}/refund`: cancelación antes de capturar y reembolso sandbox con reversión (rechazado si el saldo ya se liquidó).
- `GET /driver/balance`: disponible, pendiente, movimientos, liquidaciones y aviso de que no hay banco ni transferencia.
- `POST /driver/payouts` `{amountMinor,idempotencyKey}`: liquidación sandbox idempotente, solo contable.
- `GET /ledger/reconciliation`: diagnóstico local de asientos balanceados.
- `GET /admin/drivers`, `GET /admin/payments` (con conciliación), `GET /admin/trips`: lecturas agregadas del panel admin, también protegidas por `x-nova-admin`.
- No hay Stripe ni Apple/Google Pay: sin credenciales se implementó un proveedor sandbox explícito.

### Seguridad, soporte y administración (fase 7)

- `POST /safety/incidents` `{category,severity?,description,tripId?}`: incidencia del pasajero/conductor. `GET /safety/incidents[/{id}]`: solo las propias.
- `POST /support/tickets` `{subject,message,tripId?}`, `GET /support/tickets[/{id}]`, `POST /support/tickets/{id}/messages` `{message}`: soporte local con hilo; un ticket cerrado no recibe mensajes.
- Admin local con `x-nova-admin: NOVA_ADMIN_KEY` (≥16 caracteres, comparación constante, 503 si no está configurada): `GET /admin/incidents`, `POST /admin/incidents/{id}/status` `{status:TRIAGED|RESOLVED|DISMISSED,note?}`, `GET /admin/tickets`, `POST /admin/tickets/{id}/reply`, `POST /admin/tickets/{id}/close`, `GET /admin/audit`, `GET /admin/overview`.
- La auditoría guarda IDs y metadatos acotados, nunca la clave ni descripciones libres. No es RBAC de producción.

Reintentar confirmación usa **mismo idempotencyKey y cuerpo idéntico**. Clave reutilizada con datos distintos409; cotización consumida con otra clave409; vencida410. La transacción SQLite y constraint único impiden duplicados concurrentes. Repetición idéntica ya confirmada devuelve la misma reserva incluso si después vence la cotización. Cancelación es idempotente y conserva el registro para auditoría local dentro de retención.

## Proveedores y privacidad

Live usa [Photon](https://github.com/komoot/photon) para búsqueda y [OSRM](https://project-osrm.org/docs/v5.24.0/api/) para geometrías por calles. Datos © OpenStreetMap contributors. Son servidores públicos de demostración, sin SLA, apropiados solo para pruebas moderadas; no contratados ni recomendados para producción. No se hacen pagos ni se asume disponibilidad perpetua.

Las búsquedas y coordenadas del itinerario **se envían al proveedor externo cuando se elige live**. No se registran coordenadas/perfiles en logs. Cache de proveedor máximo100 entradas/5min; hasta2MB por respuesta mediante lectura de stream y timeout10s. Peticiones nuevas espaciadas500ms. Errores externos502 y límites429 visibles, jamás se cambian silenciosamente a datos demo. Demo funciona sin red mediante catálogo sintético y ruta ortogonal claramente marcada, no calles reales.

SQLite conserva geometría/rutas ligadas a solicitudes hasta7días después de creación o de la fecha programada (programación permitida hasta30días); purga al iniciar, cada minuto mientras corre y al consultar actividad, eliminando primero reservas vencidas, después cotizaciones y rutas sin referencias. Esto no es un proceso de retención de producción ni corre mientras el servicio está apagado. No hay historiales GPS continuos. Evitar datos sensibles reales en este entorno.

## Tarifas de prueba

Reglas ilustrativas en `src/pricing.ts`, versión `merida-local-sandbox-v1`: base/km/minuto por categoría e impuesto de ejemplo16%. **No son tarifas comerciales aprobadas ni una determinación fiscal.** Sin peajes/demanda/promociones no se inventan cargos. `NOVA_PRICING_JSON` permite reemplazar todas las tasas con enteros no negativos y versión explícita; se valida al arrancar. Backend calcula desglose, redondea cada partida y suma centavos enteros.

## Verificación real

`npm test`:45 pruebas aprobadas, incluidos HTTP real,6 confirmaciones concurrentes, idempotencia/fingerprint, propiedad de recursos, vencimiento de cotización, restart SQLite, retención, límites de coordenadas/programación/notas, origen CORS, respuesta cartográfica inválida/excesiva y error upstream sin fallback; además tarifas, dispatch de viajes, PIN y máquina de estados, y WebSocket real con límites de conexión/mensajes.

Pendiente antes de producción: Postgres/PostGIS y migraciones, identidad real/JWT/rotación/RBAC, rate limits compartidos, cuotas y contratos de proveedores, observabilidad/auditoría comercial y operaciones de viaje. Estas responsabilidades no se presentan como implementadas.

Pruebas de red reales: Photon devolvió5resultados para Paseo de Montejo tras configurar idioma default (el servidor público no admite es); OSRM devolvió2rutas reales de6616m/554s y8587m/703s para el escenario de Mérida. Sin afirmar tráfico ni precios comerciales.
