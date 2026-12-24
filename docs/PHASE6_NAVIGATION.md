# FASE 6 · Navegación avanzada · 21 de diciembre de 2026

Bloque ejecutado sobre las fases 0–5. **No se integró el Mapbox Navigation SDK, no hay voz nativa, ni mapas offline, ni GPS real.** Lo que el entorno no permite verificar no se simula como si existiera: se implementa un núcleo de navegación determinista y probado, más una pantalla de **simulación explícita** sobre la geometría real de la ruta del viaje.

## Funcionalidades implementadas

### Paquete `packages/mobile/navigation_engine` (`nova_navigation_engine`)
- **Geometría**: distancia de gran círculo, rumbo, delta de giro firmado, interpolación y proyección punto-segmento en un plano local (equirectangular, adecuado a escala urbana).
- **Ruta** (`NavigatorRoute`): longitudes acumuladas, posición y rumbo por distancia recorrida, snapping al segmento más cercano (distancia recorrida y desviación perpendicular), y cola restante para recalcular.
- **Motor** (`NavigationEngine`): progreso monótono (una corrección ruidosa no hace retroceder el viaje), distancia restante, ETA (por duración de ruta o velocidad), detección de **fuera de ruta**, llegada y estado inmutable por actualización. No inventa posiciones: solo procesa mediciones recibidas.
- **Instrucciones giro a giro**: maniobras detectadas por cambio de rumbo (leve/giro/U), textos en español con distancia, símbolo de maniobra y llegada.
- **Cámara dinámica**: rumbo, inclinación y zoom en función de la velocidad y del estado.
- **Suavizado GPS**: filtro de Kalman de velocidad constante por eje con varianza de medición = precisión². Se **midió** la mejora: en una pista sintética con ruido de ±15 m el RMS baja más de un 20% (la prueba exige < 80% del error sin filtrar). No se declara una mejora en dispositivo real porque no se probó.

### Aplicación Rider
- `navigation_screen.dart`: reproduce la ruta del viaje a velocidad simulada, con mapa NovaMap recentrado por tramos, instrucción actual, progreso, distancia/tiempo restantes, pausa/reanudación, **desvío simulado** y **recalculo**.
- El panel del conductor ofrece «Abrir navegación simulada» cuando el viaje activo incluye la geometría de la ruta; `TripView` ahora expone las coordenadas de la ruta que ya devolvía la API al conductor.

## Archivos creados

- `packages/mobile/navigation_engine/pubspec.yaml`, `analysis_options.yaml`
- `packages/mobile/navigation_engine/lib/nova_navigation_engine.dart`
- `packages/mobile/navigation_engine/lib/src/{geo,route,instructions,engine,camera,smoothing}.dart`
- `packages/mobile/navigation_engine/test/navigation_engine_test.dart`
- `apps/rider_mobile/lib/features/trips/navigation_screen.dart`
- `docs/PHASE6_NAVIGATION.md`

## Archivos modificados

- `apps/rider_mobile/pubspec.yaml` / `pubspec.lock` (dependencia de ruta `nova_navigation_engine`)
- `apps/rider_mobile/lib/features/trips/trip_api.dart` (coordenadas de ruta en la vista del conductor)
- `apps/rider_mobile/lib/features/trips/driver_trips_panel.dart` (acceso a la simulación)
- `apps/rider_mobile/test/trips_test.dart` (prueba de la pantalla de navegación)
- `README.md`, `ROADMAP.md`, `TESTING.md`, `ARCHITECTURE.md`, `AGENTS.md`, `docs/FILE_MANIFEST.txt`

## Decisiones arquitectónicas

1. **Núcleo puro en Dart, desacoplado de Mapbox.** Permite pruebas deterministas y reutilización por Rider y Driver; el adaptador cartográfico sigue siendo la frontera existente.
2. **Simulación sobre geometría real, no GPS falsificado.** La pantalla declara que es una simulación y no se presenta como navegación en dispositivo.
3. **Map matching por proyección local** en vez de una biblioteca geoespacial pesada: suficiente para tramos urbanos de pocos kilómetros y verificable.
4. **Kalman solo si se mide una mejora**: la prueba compara RMS con y sin filtro; el filtro no se cablea a un stream de GPS porque no existe en este entorno.
5. **Recálculo de demostración** sobre la cola de la misma ruta (no hay servicio de ruteo alternativo desde una posición desviada); en producción se pediría una ruta nueva a OSRM/Mapbox y se reiniciaría el progreso.
6. **El servidor y el SDK nativo no se sustituyen**: la navegación de producción requiere el SDK oficial y permisos de ubicación en segundo plano justificados.

## Comandos ejecutados y resultados reales

| Comando | Resultado |
| --- | --- |
| `flutter pub get` en `navigation_engine` | Dependencias resueltas |
| `flutter analyze` en `navigation_engine` | `No issues found!` |
| `flutter test` en `navigation_engine` | **8 aprobadas, 0 fallos** |
| `flutter test` en `rider_mobile` | **43 aprobadas, 1 omitida** (guard) |
| `flutter analyze` en `rider_mobile` | `No issues found!` |
| `npm --prefix services/api test` | 39 aprobadas (sin cambios de backend en esta fase) |
| `python3 scripts/build_web.py` | `✓ Built build/web` |

## Errores encontrados y corregidos

- `pubspec.yaml` inválido por dos puntos sin comillas en la descripción → comillas y `pub get` correcto.
- Inserción de UI con indentación distinta a la esperada → se ajustó el bloque exacto.
- Falta de import de `NavigationScreen` en el panel del conductor → añadido.
- Import sin uso de `tripMoney` en la pantalla de navegación → eliminado.

## Limitaciones reales

- **Mapbox Navigation SDK no integrado** (requiere dependencias nativas y no se validó en este entorno).
- **Sin voz/TTS**, sin instrucciones nativas, sin carriles ni datos de tráfico reales: OSRM devuelve geometría, no pasos.
- **Sin mapas offline**, sin vehículos 3D, sin CarPlay/Android Auto, sin navegación en segundo plano.
- **Sin GPS real** en la app: el motor de suavizado no está conectado a un stream del dispositivo; la pantalla reproduce la ruta.
- Recálculo de demostración sobre la misma geometría; no consulta un proveedor de ruteo.
- No se midieron FPS, batería, memoria ni precisión GPS real.
- Android no compilado; sin dispositivos físicos.

## Integraciones pendientes y credenciales

- Mapbox Navigation SDK (iOS/Android) y su configuración nativa; permisos de ubicación en segundo plano justificados.
- TTS nativo (AVSpeechSynthesizer / Android TextToSpeech) o proveedor de voz.
- Mapas offline y estilos compatibles con licencia.
- Dispositivo físico para validar GPS, brújula, voz y consumo.
- Tráfico en tiempo real y servicio de ruteo de producción.

## Siguientes pasos

1. Revisión de la simulación en el panel del conductor.
2. Fase 7: seguridad y administración (incidencias, soporte, auditoría, roles) con lo que el entorno permita verificar.
3. Cuando haya dispositivo/SDK: integrar navegación nativa real, voz y offline, y medir rendimiento.
