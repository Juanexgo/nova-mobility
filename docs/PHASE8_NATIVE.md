# FASE 8 · Ecosistema nativo · 22 de diciembre de 2026

Estado: **Live Activities en iOS implementadas y verificadas en simulador**. El resto de la fase (Dynamic Island con captura visual, notificaciones Android, CarPlay, Android Auto, push, biometría, Apple/Google Pay) **no está implementado** y se documenta como pendiente. No se simula ninguna capacidad nativa.

## Matriz de capacidades

| Elemento del brief | Plataforma | Estado | Evidencia / bloqueo |
| --- | --- | --- | --- |
| Live Activities | iOS | ✅ Implementado y verificado | Extensión WidgetKit `NOVAProgress` embebida; prueba de integración real en simulador: start → update → end con ActivityKit (`+1: All tests passed!`) |
| Dynamic Island | iOS | ◐ UI incluida, sin captura visual | El widget define `dynamicIsland` (expandido, compacto, mínimo); no se pudo capturar la isla en pantalla durante la prueba |
| Notificaciones de progreso Android | Android | ❌ No implementado | Sin Android SDK cmdline-tools ni emulador |
| CarPlay | iOS | ❌ No implementado | Requiere entitlement de Apple, categoría de navegación aprobada y Mapbox Navigation SDK |
| Android Auto | Android | ❌ No implementado | Requiere SDK de Android Auto, cuenta de desarrollador y plantillas aprobadas |
| Notificaciones APNs / FCM | iOS/Android | ❌ No implementado | Cuentas, certificados/claves y proveedor de push |
| Face ID / biometría | iOS/Android | ❌ No implementado | Requiere flujo nativo y dispositivo |
| Apple Pay / Google Pay | iOS/Android | ❌ No implementado | Cuentas, entitlements y proveedor de pagos (fase 5) |

## Implementado: Live Activity del viaje activo (iOS)

- **Extensión WidgetKit/ActivityKit** `ios/TripActivity/` (`NOVAProgress`), embebida en `Runner.app/PlugIns`, con `Info.plist` propio y bundle `mx.novamobility.novaRider.NOVAProgress`.
- **Atributos compartidos** entre app y extensión (`TripActivityAttributes.swift`): estado, instrucción, kilómetros y minutos restantes y nombre del conductor de prueba. **Nunca** incluye PIN, identidad ni ubicación precisa.
- **Interfaz** para pantalla de bloqueo e isla dinámica en `TripActivityLiveActivity.swift` con el estilo obsidiana/azul de NOVA.
- **Puente Flutter→Swift** `nova.live_activity` en `AppDelegate.swift` con métodos `start`, `update` y `end`, guardado por `@available(iOS 16.2, *)` y con manejo de errores.
- **Servicio Dart** `live_activity.dart` que es no-op fuera de iOS (web y Android no se rompen).
- **Sincronización con el viaje**: el panel de NOVA Driver inicia la actividad cuando hay un viaje activo, la actualiza al cambiar de estado y la finaliza cuando el viaje termina o se cancela.
- `NSSupportsLiveActivities` activado en `Runner/Info.plist`.

## Verificación real

| Comprobación | Resultado |
| --- | --- |
| `flutter build ios --simulator --debug --no-codesign` | `✓ Built build/ios/iphonesimulator/Runner.app` (36.0 s) |
| Extensión embebida | `Runner.app/PlugIns/NOVAProgress.appex`, bundle ID correcto |
| `flutter test integration_test/live_activity_ios_test.dart -d <simulador>` | **1 aprobada** (`00:04 +1: All tests passed!`, Xcode build 64.7 s) |
| Pruebas unitarias del puente Dart | **2 aprobadas** (envía solo datos de progreso en iOS; no-op fuera de iOS) |
| `flutter test` completo | **47 aprobadas, 1 omitida** (guard) |
| `flutter analyze` | `No issues found!` |
| `flutter build web` | `✓ Built` |

No se probó en dispositivo físico. Hay un iPhone conectado por Wi-Fi en el entorno, pero no se usó: requiere firma, confianza y autorización explícita del usuario.

## Archivos creados

- `apps/rider_mobile/ios/TripActivity/{TripActivityAttributes.swift,TripActivityLiveActivity.swift,Info.plist}`
- `apps/rider_mobile/lib/features/trips/live_activity.dart`
- `apps/rider_mobile/test/live_activity_test.dart`
- `apps/rider_mobile/integration_test/live_activity_ios_test.dart`

## Archivos modificados

- `apps/rider_mobile/ios/Runner/AppDelegate.swift` (canal `nova.live_activity`)
- `apps/rider_mobile/ios/Runner/Info.plist` (`NSSupportsLiveActivities`)
- `apps/rider_mobile/ios/Runner.xcodeproj/project.pbxproj` (target `NOVAProgress`, embed de extensión, dependencia)
- `apps/rider_mobile/lib/features/trips/driver_trips_panel.dart` (sincronización)
- `README.md`, `ROADMAP.md`, `TESTING.md`, `docs/PENDING_INTEGRATIONS.md`, `docs/FILE_MANIFEST.txt`

## Decisiones

1. **Extensión WidgetKit real**, no una notificación disfrazada: es la única forma soportada de Live Activity.
2. **Atributos mínimos y sin datos sensibles**; el PIN nunca llega a la isla ni a la pantalla de bloqueo.
3. **Canal propio** en vez de un plugin externo para mantener el control y evitar dependencias nativas no auditadas.
4. **No-op fuera de iOS** para conservar web y Android.
5. **La UI de Dynamic Island se declara sin verificación visual**, aunque compile y esté incluida.

## Limitaciones

- Sin captura visual de Dynamic Island/pantalla de bloqueo; la verificación es funcional (ActivityKit aceptó start/update/end).
- Sin push de actualizaciones: las actualizaciones salen del proceso de la app.
- El sistema limita la duración de una Live Activity (máx. ~8 h visible / 12 h); no hay recuperación tras cierre forzado.
- El flujo completo de viaje en la UI del simulador no se automatizó: la integración se probó por canal nativo, no recorriendo la app.
- Sin notificaciones Android, CarPlay, Android Auto, push, biometría ni pagos nativos.
- Android no compilado; sin dispositivo físico.

## Siguientes pasos

1. Captura visual de Dynamic Island con un viaje activo en simulador o dispositivo (con autorización).
2. Notificación de progreso Android cuando exista el SDK.
3. Push de Live Activities (APNs) y CarPlay/Android Auto solo con entitlements aprobados.
