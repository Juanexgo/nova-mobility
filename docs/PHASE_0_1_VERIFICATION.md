# Verificación PHASE 0 / PHASE 1 · 21 de diciembre de 2026

Workspace: `/Users/juancanul/Developer/nova-mobility`. Se partió del trabajo previo del 15–16 de diciembre (fases 0–2 y parte de fase 3 en localhost) sin sobrescribirlo ni eliminarlo, y se completó una segunda pasada de verificación con foco en tres puntos pendientes: **Mapbox Standard real**, **auditoría de accesibilidad** y **splash/icono en simulador iOS**. El token público de Mapbox se aportó como variable de entorno/`--dart-define` y no está escrito en el repositorio.

## 1. Herramientas y entorno

| Herramienta | Resultado real |
| --- | --- |
| Flutter | 3.44.6 en `~/.local/share/fieldpulse/flutter` (no está en PATH; se usa vía `scripts/flutter.sh`) |
| Dart | 3.12.2 · DevTools 2.57.0 |
| `flutter doctor -v` | Web/Chrome ✓ · Network ✓ · Xcode 26.6 presente · **Android cmdline-tools ausente** · **CocoaPods no instalado** (el proyecto iOS usa SwiftPM y compila) |
| Node.js / pnpm / Docker / Git | v24.13.1 · pnpm 12.6.0 · Docker 29.4.3 · Git 2.50.1 (rama `main`) |
| Xcode | 26.6 (Build 17F113) con runtime **iOS 26.5** |
| Simulador iOS | `NOVA iPhone 17` · UDID `E9112AAF-FFC7-4171-B9FC-8C413949A9E1` · app `mx.novamobility.novaRider` |
| Chrome | Navegador real controlado por CDP en `http://127.0.0.1:9333`; web servida en `http://127.0.0.1:8787` y API en `http://127.0.0.1:8788` |

No se usó `sudo`, no se instalaron herramientas globales y no se realizaron pagos ni publicaciones.

## 2. Resultados de la verificación ampliada

### 2.1 Mapbox Standard real (web y iOS)

- **Token público `pk.`**: validado contra `https://api.mapbox.com/styles/v1/mapbox/standard` (HTTP 200; Mapbox GL JS vendor 3.37.1). Se pasa únicamente con `NOVA_MAPBOX_PUBLIC_TOKEN='pk…' python3 scripts/build_web.py` o `--dart-define=MAPBOX_ACCESS_TOKEN='pk…'`; nunca se escribe en archivos del repo ni se imprime en logs.
- **Web (Chrome real, flujo completo Welcome → Auth → OTP → Registro → Permisos → Home)**:
  - `map settled`: `hasMapboxClass=true`, `hasMaplibreClass=false`, `canvasCount=1` (500×813), `imageTilesLoaded=22`, `failedRequests=[]`, `statusHidden=true`, `appErrorBanner=false`.
  - Scripts cargados en el iframe: `["mapbox-gl.js","nova-map.js"]` (un solo renderer). Atribución visible: `© Mapbox © OpenStreetMap Improve this map`.
  - `iframe.title` y nombre accesible: `Mapa geográfico de NOVA con Mapbox Standard`.
  - Consola: `consoleErrors=[]`; red: `networkFailed=[]`.
  - Cambio 2D↔3D y cambio de tema claro/oscuro probados en oscuro y claro con el mapa Mapbox activo: sin errores, sin banner de fallo y sin peticiones fallidas.
  - Evidencia: `docs/evidence/2026-12-21/01-web-mapbox-dark.jpg`.
- **Causa raíz corregida**: cargar `maplibre-gl.js` y `mapbox-gl.js` en la misma página rompía el worker de Mapbox GL JS (`Cannot read properties of undefined (reading 'omit')` en `dispatchTile`), dejando el mapa en blanco y mostrando el banner de error. Solución: carga perezosa de **un solo renderer** por iframe según proveedor en `web/maps/nova-map.js` (`loadSdk`), sin precargar renderers en `nova-map.html`; título del iframe dinámico en `web_map.dart`; pruebas del puente actualizadas.
- **Fallback sin token (Chrome real, build temporal sin token)**: cargó solo `maplibre-gl.js`/`maplibre-gl.css` y `nova-map.js`; `maplibreClass=true`, `mapboxClass=false`, `mapboxRequests=0`, 5 recursos de teselas OpenFreeMap, `statusHidden=true`, sin fallos de red; mapa oscuro 3D de Mérida renderizado. Evidencia: `docs/evidence/2026-12-21/02-web-fallback-maplibre.jpg`. El comportamiento sin token se conserva.
- **iOS nativo (simulador, no dispositivo físico)**:
  - Build con token: `flutter build ios --simulator --debug --no-codesign --dart-define=APP_ENV=development --dart-define=DEMO_MODE=true --dart-define=MAPBOX_ACCESS_TOKEN='pk…'` → `✓ Built build/ios/iphonesimulator/Runner.app` (52.6 s en la última compilación limpia de la app normal; también hubo un build previo sin token y otro con token de 76.8 s / 68.8 s).
  - Prueba de integración en simulador (`apps/rider_mobile/integration_test/mapbox_ios_test.dart`, añadida en este bloque): monta `HomeScreen` con el tema oscuro, configura `MapboxOptions.setAccessToken(NovaMap.token)`, espera carga de red y verifica `MapWidget`, saludo `Hola, Ana`, indicador `Mapbox Standard · token público configurado` y ausencia del banner de error. Resultado real: `00:39 +1: All tests passed!` (Xcode build 43.0 s).
  - Captura real del simulador durante esa prueba: mapa Mapbox Standard oscuro con Mérida, etiquetas/POIs, controles 2D, brújula, tema y panel «¿A dónde vamos?». Evidencia: `docs/evidence/2026-12-21/06-ios-mapbox-native.jpg`.
  - Límite: la prueba monta `HomeScreen` directamente (no automatiza el flujo de login nativo Welcome → Auth → OTP → Home) y se ejecutó en simulador, no en iPhone físico. La app normal sí se instaló/ejecutó en simulador y mostró splash, Welcome y el icono.

### 2.2 Accesibilidad (árbol AX real, semántica y contraste WCAG)

- **Árbol de accesibilidad de Chrome (CDP `Accessibility.getFullAXTree` + inspección de `flt-semantics`)** sobre el flujo completo Welcome → Auth → OTP → Registro → Permisos → Home:
  - Welcome: `Comenzar`, `Ya tengo una cuenta`, `Quiero conducir · NOVA Driver`.
  - Auth: `Volver`, `Tema`, `País México (+52)`, textbox `Número de teléfono`, `Continuar`, `Privacidad y condiciones de desarrollo`.
  - OTP: `Volver`, `Tema`, textbox `Código de seis dígitos`, `Reenviar en 60s`, `Verificar código`, `Privacidad y condiciones de desarrollo`.
  - Registro: `Volver`, `Tema`, textboxes `Nombre` y `Apellidos`, checkbox `Entiendo el uso local de mis datos en esta demo.`, `Continuar`, `Privacidad y condiciones de desarrollo`.
  - Permisos: `Activar ubicación`, `Ahora no`.
  - Home: `NOVA Driver`, `Cuenta`, `Cambiar a 2D`, `Usar mi ubicación`, `Cambiar tema`, `Restaurar panel`, `Viajar`, `Actividad`, `Pagos`, `Cuenta`, `Buscar destino`, `Seleccionar punto de recogida También puedes usar coordenadas`, `Iframe: Mapa geográfico de NOVA con Mapbox Standard`, `Explorar sistema de diseño`.
  - Resultado: todos los controles interactivos del flujo tienen nombre accesible; ningún botón sin nombre; el iframe del mapa tiene nombre accesible y refleja el proveedor activo.
- **Hallazgos corregidos**:
  - Botón 2D/3D anunciaba nombre duplicado `Cambiar a 2D 2D`: se excluyó el texto del icono con `ExcludeSemantics`; ahora el árbol AX expone un único `Cambiar a 2D` / `Cambiar a 3D`. Prueba añadida en `test/home_test.dart` (`perspective control exposes one accessible name`).
  - Acción `Buscar destino` aparecía como `group` y no como botón: se envolvió en `Semantics(button: true, label: 'Buscar destino', excludeSemantics: true)`; ahora el AX la expone como `button` con ese nombre.
  - Enlaces/textos con `colorScheme.primary` en tema oscuro usaban `#2563EB` sobre obsidiana (`#09090B`): contraste **3.85:1**, por debajo de WCAG AA 4.5:1 para texto normal. Se cambió el primario del tema oscuro a `#60A5FA` (**7.83:1** sobre obsidiana; 5.86:1 sobre grafito) y `onPrimary` a obsidiana; los botones rellenos `NovaButton` conservan azul `#2563EB` con texto blanco (5.17:1).
  - Texto de éxito en tema oscuro (`booking_activity.dart`) usaba `#15803D` sobre superficie oscura (~3.97:1): ahora usa `#4ADE80` en oscuro (8.55:1 sobre grafito, 11.42:1 sobre obsidiana) y `#15803D` en claro (5.02:1 sobre blanco, 4.60:1 sobre perla).
- **Contraste WCAG 2.x calculado** (fórmula de luminancia relativa) y cubierto por la prueba `semantic theme colors meet WCAG AA text contrast (4.5:1)` en `packages/mobile/design_system/test/design_system_test.dart`:

  | Combinación | Contraste | AA texto normal (≥4.5:1) |
  | --- | --- | --- |
  | Perla `#F5F5F4` sobre obsidiana `#09090B` | 18.24:1 | ✅ |
  | Blanco sobre azul `#2563EB` (botones rellenos) | 5.17:1 | ✅ |
  | Primario oscuro `#60A5FA` sobre obsidiana `#09090B` | 7.83:1 | ✅ |
  | Primario oscuro `#60A5FA` sobre grafito `#27272A` | 5.86:1 | ✅ |
  | Error oscuro `#FCA5A5` sobre obsidiana `#09090B` | 10.48:1 | ✅ |
  | Error oscuro `#FCA5A5` sobre grafito `#27272A` | 7.85:1 | ✅ |
  | Error claro `#B91C1C` sobre perla `#F5F5F4` | 5.93:1 | ✅ |
  | Éxito oscuro `#4ADE80` sobre grafito `#27272A` | 8.55:1 | ✅ |
  | Éxito oscuro `#4ADE80` sobre obsidiana `#09090B` | 11.42:1 | ✅ |
  | Éxito claro `#15803D` sobre blanco / perla | 5.02:1 / 4.60:1 | ✅ |
  | Primario oscuro anterior `#2563EB` sobre obsidiana (corregido) | 3.85:1 | ❌ → corregido |

- **Límite explícito**: **no se ejecutó VoiceOver ni TalkBack en un dispositivo físico** ni una revisión manual con lector de pantalla; tampoco se auditó el árbol de accesibilidad nativo de iOS/Android. La evidencia de accesibilidad es el árbol AX de Chrome, las pruebas de semántica de Flutter y el cálculo de contraste WCAG anterior. `silver #A1A1AA` sobre perla da 2.35:1 y no se usa como color de texto.

### 2.3 Splash e icono en simulador iOS

- **Icono en SpringBoard**: tras instalar `Runner.app` en `NOVA iPhone 17`, el icono obsidiana con la N blanca y etiqueta `NOVA` aparece en la pantalla de inicio. Evidencia: `docs/evidence/2026-12-21/03-ios-icon.jpg`.
- **Splash nativo**: se grabó el lanzamiento con `xcrun simctl io recordVideo` y se extrajeron fotogramas cada 0.1 s con AVFoundation. Los fotogramas muestran fondo obsidiana con la marca N blanca durante ~0.6–0.7 s y luego la transición a Welcome. Evidencias: `docs/evidence/2026-12-21/04-ios-splash.jpg` y `05-ios-welcome.jpg` (Welcome real en simulador, build de depuración).
- La captura inicial `ios-00-splash.png` del bloque anterior se tomó antes de que el splash apareciera y **no** se usó como evidencia; la evidencia válida es la extraída del video de lanzamiento.
- No se verificó splash/icono en Android (cmdline-tools ausente) ni en dispositivo físico.

## 3. Comandos ejecutados y resultados reales

| Comando | Resultado |
| --- | --- |
| `flutter analyze` en `apps/rider_mobile` | `No issues found!` (incluye `integration_test/`) |
| `flutter analyze` en `packages/mobile/design_system` | `No issues found!` |
| `flutter analyze` en `packages/mobile/map_engine` | `No issues found!` |
| `flutter test` en `apps/rider_mobile` | **35 aprobadas, 1 omitida** (la omitida es el guard de producción, ejecutado aparte) |
| `flutter test --dart-define=APP_ENV=production --dart-define=DEMO_MODE=true test/config_guard_test.dart` | **1 aprobada** (modo demo rechazado en producción) |
| `flutter test` en `packages/mobile/design_system` | **3 aprobadas** (incluye contraste WCAG AA) |
| `npm run test:maps` (puente web Mapbox/MapLibre) | **4 aprobadas, 0 fallos** |
| `npm --prefix services/api test` | **24 aprobadas, 0 fallos** |
| `NOVA_MAPBOX_PUBLIC_TOKEN='pk…' python3 scripts/build_web.py` | `✓ Built build/web` |
| Auditoría Chrome CDP del flujo completo con token | Flujo hasta Home OK; mapa Mapbox Standard cargado; 22 teselas; 0 fallos; 0 errores de consola; AX revisado |
| Build web temporal sin token + prueba en Chrome | `✓ Built`; MapLibre/OpenFreeMap 3D oscuro cargado; 0 peticiones a Mapbox; sin fallos de red |
| `flutter build ios --simulator --debug --no-codesign` con token | `✓ Built build/ios/iphonesimulator/Runner.app` (52.6 s) |
| `flutter test integration_test/mapbox_ios_test.dart -d <simulador> --dart-define=…` | **1 aprobada** (`00:39 +1: All tests passed!`); captura nativa con Mapbox Standard visible |
| `xcrun simctl install/launch/io recordVideo/screenshot` | Icono visible; splash y Welcome capturados en simulador iOS 26.5 |
| Smoke HTTP: `/health` y `/openapi.json` (API) y `/` (web) | HTTP 200; `/health` = `{"status":"ok","environment":"local-sandbox","realDispatch":false,"realPayments":false,"driverSandbox":true}` |

## 4. Archivos modificados o añadidos en este bloque

- `apps/rider_mobile/web/maps/nova-map.js`: carga perezosa de un solo SDK (`loadSdk`) según proveedor; sin cambios de contrato de mensajes.
- `apps/rider_mobile/web/maps/nova-map.html`: eliminada la precarga estática de renderers.
- `packages/mobile/map_engine/lib/src/web_map.dart`: título accesible dinámico del iframe según proveedor.
- `tests/web/map-bridge.test.cjs`: pruebas actualizadas para carga perezosa y selección exclusiva de renderer (4 pruebas).
- `apps/rider_mobile/lib/features/home/home_screen.dart`: `ExcludeSemantics` en el icono 2D/3D y `Semantics(button: true, label: 'Buscar destino', excludeSemantics: true)` en la acción de búsqueda.
- `apps/rider_mobile/test/home_test.dart`: prueba de nombre accesible único del control de perspectiva.
- `packages/mobile/design_system/lib/nova_design_system.dart`: tokens `blueDark`/`successOnDark`; primario oscuro `#60A5FA` y `onPrimary` obsidiana.
- `packages/mobile/design_system/test/design_system_test.dart`: prueba de contraste WCAG AA de colores semánticos.
- `apps/rider_mobile/lib/features/booking/booking_activity.dart`: color de texto de éxito según brillo del tema.
- `apps/rider_mobile/pubspec.yaml` / `pubspec.lock`: dependencia de desarrollo `integration_test` (SDK Flutter) para la prueba nativa de Mapbox.
- `apps/rider_mobile/integration_test/mapbox_ios_test.dart`: prueba de integración en simulador con Mapbox Standard real.
- `apps/rider_mobile/.gitignore`: ignora el `Package.resolved` duplicado que Xcode genera en `Runner.xcworkspace/xcshareddata/swiftpm/`.
- `docs/evidence/2026-12-21/`: capturas de evidencia (web Mapbox, fallback MapLibre, icono iOS, splash iOS, Welcome iOS, mapa Mapbox nativo).
- `docs/PHASE_0_1_VERIFICATION.md`, `README.md`, `ROADMAP.md`, `TESTING.md`, `DESIGN.md` y notas de actualización en documentos de fases anteriores; `docs/FILE_MANIFEST.txt` regenerado.
- Base previa del bloque: `packages/mobile/map_engine/lib/nova_map_engine.dart` (`@override` en `setRoute`/`clearRoute`).

## 5. Criterios de aceptación — PHASE 1

| Criterio | Estado | Evidencia / límite |
| --- | --- | --- |
| NOVA Rider pueda ejecutarse | ✅ | Web localhost (`127.0.0.1:8787`) y app iOS en simulador; API `/health` OK |
| Estructura mantenible | ✅ | Monorepo `apps/rider_mobile`, `packages/mobile/{design_system,map_engine}`, `services/api` |
| Design system reutilizable | ✅ | `nova_design_system` con tokens, temas claro/oscuro, componentes; analyze limpio; 3 pruebas (incluye contraste AA) |
| Icono configurado | ✅ verificado en iOS | iOS AppIcon 1024 + tamaños; Android mipmaps + adaptive; web icons; captura en SpringBoard del simulador (`03-ios-icon.jpg`). Android sin build |
| Splash funcione | ✅ verificado en iOS | Splash nativo obsidiana + N blanca visible en video de lanzamiento antes de Welcome (`04-ios-splash.jpg`); Android sin build |
| Bienvenida premium | ✅ | `WelcomeScreen` con imagen original, tipografía y CTAs; captura real en simulador (`05-ios-welcome.jpg`); prueba de texto 200% |
| Navegación entre pantallas | ✅ | GoRouter: `/`, `/auth`, `/location`, `/home`, `/driver`, `/integrations` |
| Autenticación integrada o demo identificada | ✅ demo explícita | Teléfono + OTP demo `246810`, países MX/US/ES; banner demo visible; Apple/Google/SMS real pendientes de credenciales |
| Registro funcione según el entorno | ✅ | Nombre/apellidos + consentimiento; demo bloqueado por release/production o `DEMO_MODE=false` (guard verificado) |
| Sesión persista | ✅ | FlutterSecureStorage; restauración y expiración probadas (tests + auditoría de navegador) |
| Permisos gestionados | ✅ | Pantalla contextual; permiso solo en primer plano; rechazo permite selección manual (tests) |
| Mapa 3D con credenciales válidas | ✅ web + iOS simulador | Mapbox Standard real en Chrome (22 teselas, 0 fallos) y en simulador iOS (captura `06-ios-mapbox-native.jpg`, integration test aprobada); sin token, fallback MapLibre/OpenFreeMap verificado en Chrome. No probado en iPhone físico |
| Alternar 2D/3D | ✅ | Control en Home + `setPerspective`; verificado en Chrome con Mapbox (2D↔3D) y en pruebas de flujo |
| Panel inferior dinámico | ✅ | `DraggableScrollableSheet` expandible/colapsable |
| Barra inferior ocultable | ✅ | Se oculta al explorar/expandir/teclado/panel; prueba `home_test.dart` |
| Temas claro y oscuro | ✅ | `NovaTheme.light/dark` + `ThemeMode.system` persistido; Mapbox Standard en oscuro y claro en Chrome |
| Accesibilidad y Safe Areas | ✅ parcial | SafeArea, texto 200%, árbol AX de Chrome sin controles sin nombre, `Buscar destino` como botón, nombre único 2D/3D, contraste AA con prueba; **falta VoiceOver/TalkBack en dispositivo físico y auditoría nativa** |
| Sin errores de compilación sin documentar | ✅ | Analyze limpio en 3 paquetes; build web y build iOS simulador OK; Android bloqueado por cmdline-tools ausente (documentado) |
| Pruebas ejecutadas | ✅ | 35 + 1 guard (Rider), 3 (design system), 4 (puente web), 24 (API), 1 (integración iOS) |
| Documentación actualizada | ✅ | Este informe, README, ROADMAP, TESTING, DESIGN y manifiesto regenerado |
| Integraciones externas pendientes identificadas | ✅ | Ver sección 6 |

## 6. Integraciones pendientes y credenciales necesarias

- **Mapbox**: token público `pk.` ya aportado y usado en desarrollo para web e iOS; queda pendiente un token de producción con restricciones de URL/plataforma y su gestión de secretos en CI/entorno. El token no debe commitearse.
- **SMS / OTP real, Sign in with Apple, Google Sign-In**: requieren proveedor (p. ej. Firebase Auth/Auth0/Twilio Verify), credenciales y configuración de plataformas. Mientras tanto solo existe modo demo explícito.
- **Build Android**: faltan Android SDK cmdline-tools (y Android Studio/emulador); no se compiló ni probó Android.
- **Dispositivo físico iOS/Android**: no disponible; solo simulador. VoiceOver/TalkBack, keychain/keystore con relanzamiento real y rendimiento quedan pendientes.
- **Backend comercial**: PostgreSQL/PostGIS, Prisma, Redis, WebSockets, pagos Stripe sandbox, dispatch y ledger pertenecen a fases posteriores (no iniciadas en este bloque).
- **Servicios públicos externos** (Photon, OSRM, OpenFreeMap): sin SLA; requieren internet. Los datos demo son siempre explícitos.

## 7. Limitaciones

- Las reservas son sandbox locales (SQLite, sin cobro, sin conductores reales; no hay dispatch ni viaje activo).
- La verificación nativa fue en simulador iOS; no se ejecutaron pruebas en celulares físicos ni en Android.
- La prueba de integración nativa monta `HomeScreen` directamente; no automatiza el login nativo completo.
- La auditoría de accesibilidad es web (árbol AX de Chrome) más pruebas de semántica/contraste; no sustituye una auditoría con VoiceOver/TalkBack ni revisión manual de accesibilidad nativa.
- No se midieron FPS, batería, tiempo de arranque ni memoria; no hay cumplimiento regulatorio declarado.
- La CI está preparada pero no se ejecutó en GitHub.

## 8. Siguientes pasos

1. Revisión/aprobación del usuario de la experiencia actual en `http://127.0.0.1:8787` (build con token) y en el simulador iOS.
2. Cuando haya acceso a dispositivo físico/Android: ejecutar VoiceOver/TalkBack, instalar cmdline-tools y validar build Android, y medir rendimiento real.
3. Integrar proveedor de autenticación real (SMS/Apple/Google) con credenciales; restringir el token Mapbox de producción por URL/plataforma.
4. Fases posteriores (dispatch/tiempo real, pagos sandbox, navegación avanzada, admin) permanecen fuera de este bloque.

## Evidencia visual

- `docs/evidence/2026-12-21/01-web-mapbox-dark.jpg`
- `docs/evidence/2026-12-21/02-web-fallback-maplibre.jpg`
- `docs/evidence/2026-12-21/03-ios-icon.jpg`
- `docs/evidence/2026-12-21/04-ios-splash.jpg`
- `docs/evidence/2026-12-21/05-ios-welcome.jpg`
- `docs/evidence/2026-12-21/06-ios-mapbox-native.jpg`
