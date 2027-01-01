# NOVA Mobility

[Engineering case study](docs/case-study.en.md) · [Visual walkthrough](docs/media/visual-walkthrough.mp4)

## Project overview

NOVA Mobility brings rider and driver applications, an operations console and a shared API together in a mobility platform. The local environment demonstrates booking, assignment, trips and simulated settlement in Mérida, Mexico.

![NOVA Rider map](docs/evidence/2026-12-21/01-web-mapbox-dark.jpg)

### Engineering highlights

- Flutter applications for riders and drivers, with a Next.js administration console.
- A NestJS API manages trip states and sends real-time updates over WebSockets.
- SQLite supports the local environment. The map can use MapLibre or Mapbox.

[iOS map](docs/evidence/2026-12-21/06-ios-mapbox-native.jpg) · [MapLibre view](docs/evidence/2026-12-21/02-web-fallback-maplibre.jpg)

The Spanish documentation below covers the architecture, local setup and project status.

Plataforma de movilidad con aplicaciones para pasajeros y conductores, consola administrativa y una API modular. El laboratorio local reproduce el ciclo de reserva, asignación, viaje y liquidación de prueba en Mérida, México.


## Funcionalidades

- **Rider** · búsqueda de destinos, mapa interactivo, cotización y reservas.
- **Driver** · expediente, disponibilidad, ofertas, viaje y ganancias estimadas.
- **Admin** · consulta de operaciones, incidencias y soporte.
- **API** · estados de viaje, eventos en tiempo real, pagos y balance de prueba.
- **Mapas** · MapLibre/OpenFreeMap sin token o Mapbox Standard con un token público.

## Arquitectura

~~~mermaid
flowchart LR
  Rider[Flutter Rider] --> API[NestJS API]
  Driver[Flutter Driver] --> API
  Admin[Next.js Admin] --> API
  API --> DB[(SQLite local)]
  API --> Events[WebSocket]
  Events --> Rider
  Events --> Driver
~~~

## Ejecutar localmente

Requiere Node.js 24, pnpm 12.6, Python 3 y Flutter 3.44.6.

~~~sh
pnpm install --frozen-lockfile
pnpm dev
~~~

Abre http://127.0.0.1:8787. La API escucha en http://127.0.0.1:8788. El modo demo usa el código 246810. La consola Admin se encuentra en apps/admin_web.

## Estado del proyecto

El entorno local usa datos de prueba y un ledger simulado. No procesa cobros ni liquidaciones bancarias reales. La navegación avanzada se valida mediante simulación. Las integraciones comerciales, las credenciales de proveedores y la infraestructura de producción siguen pendientes. Las aplicaciones nativas requieren sus SDK respectivos.

## Documentación

- [Arquitectura](ARCHITECTURE.md)
- [Hoja de ruta](ROADMAP.md)
- [Pruebas y resultados registrados](TESTING.md)
- [Límites e integraciones pendientes](docs/PENDING_INTEGRATIONS.md)
- [Galería de capturas](docs/evidence/2026-12-21/)
- [Licencias de recursos](assets/branding/ASSET_LICENSES.md)

Los servicios cartográficos externos requieren conexión y conservan sus atribuciones. Mapbox se carga desde su CDN oficial al configurar un token público válido.

