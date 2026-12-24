# Validación

Ejecutar con el SDK indicado en README (`scripts/flutter.sh` apunta al Flutter local).

```sh
cd apps/rider_mobile
flutter analyze
flutter test
flutter test --dart-define=APP_ENV=production --dart-define=DEMO_MODE=true test/config_guard_test.dart
flutter build web --debug --no-wasm-dry-run --dart-define=APP_ENV=development --dart-define=DEMO_MODE=true
```

En `packages/mobile/design_system`: `flutter analyze` y `flutter test`. En `packages/mobile/map_engine`: `flutter pub get` y `flutter analyze`. En la raíz: `pnpm test:api` (o `npm --prefix services/api test`) y `npm run test:maps`.

Cobertura implementada: normalización +52, OTP caducidad/reintentos/reenvíos, consentimiento, almacenamiento fallido, restauración/cierre y caducidad activa de sesión, primer inicio conectado, texto grande de bienvenida, permisos denegados con alternativa manual, visibilidad de navegación por gestos/panel, galería clara/oscura con texto 200%, doble envío bloqueado, configuración de producción con demo solicitada, nombre accesible único del control 2D/3D y contraste WCAG AA de colores semánticos del tema claro/oscuro (4.5:1).

Los tests de ubicación usan MethodChannel simulado: no prueban la hoja de permisos del SO. El test de flujo usa SessionStore en memoria; la app usa FlutterSecureStorage real. El guard se omite explícitamente en la suite development y se ejecuta aparte con production.

## Actualización 21 de diciembre de 2026 (segunda pasada)

Se autorizó y ejecutó verificación real en Chrome y en simulador iOS (no en dispositivo físico):

- **Puente web** (`tests/web/map-bridge.test.cjs`, 4 pruebas): la página no precarga renderers; el handshake aísla origen/ventana/frame; se carga solo MapLibre para `openfreemap` o solo Mapbox para `mapbox`; un token `sk.` se rechaza y el token público nunca se registra en consola ni en mensajes.
- **Web real (Chrome por CDP)**: flujo Welcome → Auth → OTP → Registro → Permisos → Home; con `NOVA_MAPBOX_PUBLIC_TOKEN` se verificó Mapbox Standard (22 teselas cargadas, 0 fallos de red/consola, sin banner de error, 2D↔3D y tema oscuro/claro). En un build temporal sin token se verificó el fallback MapLibre/OpenFreeMap 3D oscuro sin peticiones a Mapbox. Se capturó el árbol AX de Chrome en cada pantalla y se corrigieron los hallazgos de nombre accesible (ver `docs/PHASE_0_1_VERIFICATION.md`).
- **iOS simulador** (`NOVA iPhone 17`, iOS 26.5): build debug con token; `integration_test/mapbox_ios_test.dart` (1 prueba) montó Home con Mapbox Standard real y pasó (`+1: All tests passed!`), con captura del mapa oscuro de Mérida. Se capturaron icono en SpringBoard, splash nativo por fotogramas de video (`simctl io recordVideo` + AVFoundation) y Welcome. Evidencia en `docs/evidence/2026-12-21/`.
- **Conteos reales**: Rider 35 aprobadas + 1 guard omitido (guard aparte: 1 aprobada); design system 3 aprobadas; puente web 4 aprobadas; API 24 aprobadas; integración iOS 1 aprobada; analyze limpio en rider_mobile, design_system y map_engine.

Pendiente: VoiceOver/TalkBack en dispositivo físico y auditoría nativa de accesibilidad, goldens con baseline aprobado, Maestro móvil, build Android (falta Android cmdline-tools), conectividad/red real en dispositivo, persistencia keychain/keystore con relanzamiento, perfilado de FPS/batería/arranque y ejecución de CI en GitHub. No se declaran aprobados esos controles sin ejecutarlos.

## Fases 8/9 · nativo y producción (22 dic 2026)

- **Fase 8**: Live Activity iOS del viaje activo implementada. Prueba de integración real en simulador (`flutter test integration_test/live_activity_ios_test.dart -d <simulador>`) → **1 aprobada**: ActivityKit inicia, actualiza y finaliza la actividad con la extensión `NOVAProgress` embebida. Dos pruebas unitarias del puente Dart (solo progreso en iOS; no-op fuera de iOS). Suite Rider completa actual: **47 aprobadas, 1 guard omitido**. Dynamic Island compila pero no se capturó visualmente; Android/CarPlay/Android Auto siguen sin implementar. Ver `docs/PHASE8_NATIVE.md`.
- **API**: 44 aprobadas. Añade observabilidad: validación/generación de `x-request-id`, contadores y duración en `/metrics`, y comprobación de que búsquedas, sesiones y request IDs no aparecen como etiquetas.
- **Scripts**: `python3 tests/scripts/backup_local_test.py` → 2 aprobadas (copia de bases anidadas con integridad y manifiesto; fallo claro sin origen).
- **No ejecutado**: build/run Docker (daemon ausente), k6 (no instalado), builds firmadas, beta, despliegue.
- Ver `docs/PHASE9_PRODUCTION.md`.

## Fase 7 · seguridad y administración (22 dic 2026)

- **API**: 45 aprobadas. Añade incidencias con validación y rol en el viaje, aislamiento por propietario, tickets con hilo y cierre, clave admin obligatoria con fallo cerrado, transiciones finales bloqueadas y auditoría que no copia descripciones sensibles ni la clave.
- **Flutter**: 45 aprobadas + 1 guard omitido. Añade la pantalla de seguridad (incidencia vinculada al viaje y ticket) y la consola admin local (apertura con clave, resolución de incidencia y cierre de ticket) con gateways simulados.
- **NOVA Admin web** (`apps/admin_web`): `pnpm --filter @nova/admin-web build` compila con Next.js 16, TypeScript y Tailwind. Verificado en navegador real: entrada con clave local, resumen desde la API, pestaña de incidencias, acción «Resolver» y evento reflejado en Auditoría.
- **Límites**: Next.js Admin, RBAC real, soporte externo, cifrado y retención pendientes. Ver `docs/PHASE7_SAFETY_ADMIN.md` y `docs/PENDING_INTEGRATIONS.md`.

## Fase 6 · navegación (21 dic 2026)

- **Núcleo `nova_navigation_engine`**: 8 aprobadas. Longitud/interpolación/snapping, validación de rutas, progreso monótono y ETA, ETA por duración, detección de desvío con congelación y recálculo, instrucciones de giro y llegada, cámara por velocidad y **Kalman con mejora de RMS medida** sobre una pista sintética ruidosa.
- **Flutter Rider**: 43 aprobadas + 1 guard omitido. Añade la prueba de la pantalla de navegación simulada (avance, desvío y recálculo).
- **Límites**: sin Mapbox Navigation SDK, voz, offline, carriles, tráfico ni GPS real; es una simulación sobre la ruta. Ver `docs/PHASE6_NAVIGATION.md`.

## Fase 5 · pagos sandbox, ledger y Balance (21 dic 2026)

- **API**: 39 aprobadas. Añade un pago por viaje con importe del servidor, captura solo tras completar, asientos de doble partida idempotentes, cuentas de conductor/impuesto/comisión, cancelación y reembolso con reversión, rechazo de sobregiro, y liquidaciones sandbox con idempotencia. Conciliación sin referencias desbalanceadas.
- **Flutter**: 42 aprobadas + 1 guard omitido. Añade el panel de pago del viaje completado (captura y reembolso sandbox) y el panel NOVA Balance del conductor (saldo, movimientos, liquidación local).
- **Límites**: sin Stripe/Apple Pay/Google Pay, sin banco ni transferencia; el flujo de UI no se automatizó en Chrome. Ver `docs/PHASE5_PAYMENTS.md`.

## Fase 4 · movilidad en tiempo real sandbox (21 dic 2026)

- **API (`npm --prefix services/api test`)**: 34 aprobadas. Añade tarifas (desglose exacto, comisión, demanda/peaje/promoción, validaciones), viajes (oferta, aceptación, transiciones, PIN, ganancias idempotentes, reoferta, expiración, aislamiento, cancelación, ranking) y WebSocket real con `ws` (eventos secuenciados, ping, ignorar acciones, conexiones duplicadas, rate limit, origen y sesión inválidos).
- **Flutter**: 40 aprobadas + 1 guard omitido (el guard se ejecuta aparte con producción). Añade pantalla de viaje, cancelación, panel del conductor con aceptación y PIN, y cliente realtime con deduplicación y reconexión.
- **Límites**: el flujo completo Rider ↔ Driver no se automatizó en Chrome; el conductor de prueba no publica GPS; sin Redis ni Postgres. Ver `docs/PHASE4_DISPATCH.md`.

## Actualización localhost fase 2

`npm --prefix services/api test` compila TypeScript y ejecuta Node test runner con SQLite temporal, incluyendo API HTTP real local y concurrencia. Los proveedores Photon/OSRM se simulan en pruebas deterministas y se consultan aparte de forma acotada para verificar red real; el backend no convierte fallos live en demo.

La suite Rider agrega pruebas de perfiles/países y reservas: memoria por sesión, sugerencias obsoletas, TTL servidor, itinerario/paradas, confirmaciones concurrentes bloqueadas, reintentos idempotentes y UI con texto 200%. El navegador real verifica integración Flutter/iframe/API, que los widget tests no pueden cubrir.

Ver `docs/PHASE_0_1_VERIFICATION.md` para la verificación vigente y `docs/LOCALHOST_TEST_REPORT.md` para el reporte histórico del bloque localhost.
