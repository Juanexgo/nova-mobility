# FASE 5 · Pagos sandbox, ledger y NOVA Balance · 21 de diciembre de 2026

Fase 5 ejecutada sobre las fases 0–4 sin sobrescribir trabajo previo. **No hay procesamiento de tarjetas, cuenta de Stripe, Apple Pay, Google Pay, transferencias ni dinero real.** Todo pago se identifica como `sandbox` y el ledger es local (SQLite). Lo que requiere credenciales de proveedor queda explícitamente pendiente.

## Funcionalidades implementadas

### Ledger de doble partida (`services/api/src/payments/ledger.service.ts`)
- Asientos con cuentas, dirección débito/crédito e importes enteros MXN; se rechaza cualquier asiento desbalanceado, vacío, con importes no enteros o cuentas inválidas.
- **Idempotencia por referencia:** reintentar la misma operación devuelve el asiento existente y no duplica partidas.
- Convención de pasivo (`créditos − débitos`) para consultar saldos.
- Movimientos por cuenta y **conciliación** (transacciones, total de débitos/créditos y referencias desbalanceadas) expuesta en `GET /ledger/reconciliation` como diagnóstico local.
- Verificación de sobregiro para reembolsos y liquidaciones.

### Ciclo de vida del pago (`payment.service.ts`)
- Un pago por viaje (índice único) con importe, comisión e impuesto tomados del **viaje del servidor**; el cliente nunca fija el importe.
- Estados: `PAYMENT_PENDING`, `AUTHORIZED`, `CAPTURED`, `CANCELLED`, `FAILED`, `REFUNDED`, `DISPUTED`. `test_card` simula autorización; efectivo queda pendiente.
- Captura solo de un viaje **COMPLETADO**; el asiento acredita al conductor el neto, al impuesto y a la comisión de plataforma. La suma de partidas es exactamente el importe.
- Cancelación antes de capturar y reembolso con asiento inverso. El reembolso se rechaza si el saldo del conductor ya se liquidó (nunca deja saldo negativo).
- Repetición de captura/reembolso es idempotente.

### NOVA Balance del conductor
- `GET /driver/balance`: disponible, pendiente (pagos autorizados sin capturar), movimientos del ledger, liquidaciones y nota explícita de que no hay cuenta bancaria ni transferencia real.
- `POST /driver/payouts {amountMinor,idempotencyKey}`: mueve saldo disponible a una cuenta de liquidación sandbox y registra la liquidación `PAID_SANDBOX`; valida saldo, importe e idempotencia. No existe cuenta vinculada ni pago real.

### Integración con viajes
- `TripService.paymentSource` entrega al módulo de pagos, solo al pasajero del viaje, el estado, importe, comisión, neto e impuesto calculados por el servidor.
- El conductor completa el viaje → el pasajero captura el pago → el neto aparece en NOVA Balance del conductor → puede liquidarlo en sandbox.
- La estimación de ganancias del panel del conductor (`driver_earnings`) sigue separada del saldo pagadero del ledger: la primera es un escenario del viaje; el segundo solo existe al capturar el pago.

### Aplicaciones Flutter
- `payment_api.dart`: gateway tipado de pagos, balance y liquidaciones.
- `trip_screen.dart`: al completarse el viaje ofrece pago sandbox con tarjeta de prueba o efectivo, muestra el resultado y permite reembolso sandbox si está capturado.
- `driver_balance_panel.dart`: saldo disponible/pendiente, movimientos, liquidaciones y botón de liquidación sandbox en la pestaña Ganancias.

## Archivos creados

- `services/api/src/payments/{ledger.service,payment.service,payments.controller,payments.module}.ts`
- `services/api/test/payments.test.ts`
- `apps/rider_mobile/lib/features/payments/{payment_api,driver_balance_panel}.dart`
- `apps/rider_mobile/test/payments_test.dart`
- `docs/PHASE5_PAYMENTS.md`

## Archivos modificados

- `services/api/src/trips/trip.service.ts` (consulta de pago del viaje, solo al pasajero)
- `services/api/src/{app,openapi}.ts`
- `.env.example` (`NOVA_PAYMENTS_DB_PATH`)
- `apps/rider_mobile/lib/features/trips/trip_screen.dart`
- `apps/rider_mobile/lib/features/booking/booking_screen.dart`
- `apps/rider_mobile/lib/features/driver/driver_screen.dart`
- `apps/rider_mobile/lib/main.dart`
- `README.md`, `ROADMAP.md`, `TESTING.md`, `ARCHITECTURE.md`, `AGENTS.md`, `services/api/README.md`, `docs/FILE_MANIFEST.txt`

## Decisiones arquitectónicas

1. **Proveedor sandbox explícito en vez de simular Stripe.** Sin credenciales no se inventa una integración; el modelo de datos y la máquina de estados quedan preparados para un proveedor real.
2. **Importe determinado por el backend** desde el viaje y su cotización inmutable.
3. **Ledger separado del pago:** el pago es el hecho comercial; el asiento es su efecto contable idempotente. Un reintento no duplica dinero.
4. **Captura posterior al viaje completado:** evita reconocer ingresos de un viaje no terminado.
5. **Comisión e impuesto separados en cuentas distintas**; si la comisión no cubre el impuesto configurado se rechaza en vez de generar un asiento negativo.
6. **Liquidación sandbox con idempotencia** y sin datos bancarios: no se almacenan números de cuenta y no se simula una transferencia.
7. **Un solo proceso y una conexión SQLite:** la secuencia de operaciones síncronas de Node evita intercalados; no se presenta como recuperación distribuida ante caídas.

## Comandos ejecutados y resultados reales

| Comando | Resultado |
| --- | --- |
| `npm --prefix services/api test` | **39 aprobadas, 0 fallos** (34 previas + 5 de pagos/ledger/Balance) |
| `cd apps/rider_mobile && ../../scripts/flutter.sh test` | **42 aprobadas, 1 omitida** (guard de producción, ejecutado aparte) |
| `flutter test --dart-define=APP_ENV=production --dart-define=DEMO_MODE=true test/config_guard_test.dart` | **1 aprobada** |
| `../../scripts/flutter.sh analyze` | `No issues found!` |
| `npm run test:maps` | 4 aprobadas |
| `flutter build web --debug --no-wasm-dry-run …` | compilación web correcta |

## Pruebas añadidas

- **API:** importe desde el viaje ignorando el del cliente, un pago por viaje, conflicto de método, autorización vs pendiente; captura bloqueada antes de completar, asiento balanceado, idempotencia de captura, saldo del conductor = neto, cuentas de impuesto y comisión; aislamiento por propietario y transiciones inválidas; liquidación sandbox que mueve solo el disponible, rechazo de sobregiro, idempotencia por clave y conflicto de clave; reembolso que revierte a cero y es idempotente; conciliación sin asientos desbalanceados.
- **Flutter:** viaje completado con pago sandbox capturado y reembolsado; panel de balance con saldo disponible, movimientos y liquidación local.

## Errores encontrados y corregidos

- El módulo de pagos necesitaba el servicio de viajes sin crear una dependencia circular: se resolvió en una sola dirección (`PaymentsModule` importa `TripsModule`) y la captura vuelve a validar el viaje.
- Se evitó anidar transacciones SQLite: el ledger abre su propia transacción y la actualización del pago es condicional e idempotente.
- `pnpm add` había eliminado el marcador `allowBuilds` del workspace; se restauró para no tocar configuración ajena.

## Limitaciones reales

- **Sin Stripe, Apple Pay ni Google Pay**: no hay tokenización de tarjetas, webhooks, firmas, captura real, disputas ni conciliación con un proveedor. `DISPUTED` existe en el tipo pero no hay flujo de disputa.
- Sin cuenta bancaria vinculada ni transferencias: las liquidaciones son solo asientos contables.
- SQLite local de un proceso, sin PostgreSQL ni aislamiento multi-instancia.
- `x-nova-session` sigue siendo una partición local, no autenticación de producción.
- El flujo de pago de la UI no se ejecutó de punta a punta en Chrome en este bloque; la evidencia es la API real y pruebas de widgets.
- Android no se compiló; sin dispositivos físicos.
- No se midió rendimiento ni se ejecutó CI.

## Integraciones pendientes y credenciales

- Stripe (claves de prueba, webhooks firmados, métodos de pago) y habilitación comercial en México.
- Apple Pay / Google Pay con sus credenciales y configuración nativa.
- Proveedor de liquidaciones compatible con México y cuenta bancaria verificada.
- Auth real, PostgreSQL/PostGIS, Redis y despliegue.
- Dispositivos físicos, Maestro/Playwright y CI en GitHub.

## Siguientes pasos

1. Revisión del usuario del flujo de viaje + pago + balance en localhost.
2. Fase 6: navegación avanzada (Mapbox Navigation SDK, voz, recálculo), sujeta a las capacidades nativas disponibles.
3. Cuando haya credenciales: sustituir el proveedor sandbox por Stripe de prueba y añadir webhooks, conciliación y liquidaciones reales.
