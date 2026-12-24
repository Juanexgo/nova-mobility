# nova_navigation_engine

Núcleo de navegación determinista de NOVA, en Dart puro y sin dependencia de Mapbox.

- `NavigatorRoute`: polilínea con longitudes acumuladas, posición/rumbo por distancia y snapping al segmento más cercano.
- `NavigationEngine`: progreso monótono, distancia y ETA restantes, detección de fuera de ruta, llegada e instrucción siguiente.
- `buildManeuvers` / `describeManeuver`: instrucciones giro a giro en español a partir de la geometría.
- `navigationCamera`: rumbo, inclinación y zoom según velocidad y estado.
- `LocationSmoother`: Kalman de velocidad constante; su mejora de RMS se verifica con una pista sintética ruidosa.

No incluye Mapbox Navigation SDK, voz, mapas offline ni GPS real. La app Rider lo usa para una simulación explícita sobre la ruta del viaje. Ver `docs/PHASE6_NAVIGATION.md`.

## Verificar

```sh
cd packages/mobile/navigation_engine
../../../scripts/flutter.sh analyze
../../../scripts/flutter.sh test
```
