# NOVA Mobility · entrega para localhost
16 de diciembre de 2026 · fases 1 y 2 para navegador.

> **Actualización 21 dic 2026:** documento histórico del 16 dic. La verificación vigente (Mapbox Standard real en web e iOS simulador, fallback sin token, accesibilidad web y splash/icono iOS) está en [`PHASE_0_1_VERIFICATION.md`](PHASE_0_1_VERIFICATION.md) y las capturas en `docs/evidence/2026-12-21/`.

Aplicación activa: http://127.0.0.1:8787
API activa: http://127.0.0.1:8788/health
Proyecto: /Users/juancanul/Developer/nova-mobility

## Implementado
Primera experiencia conectada, autenticación demo con OTP 246810 y selector MX/US/ES, perfil editable, sesión persistente/caducidad, temas persistentes, permisos del navegador y recogida manual. Iconos, recursos de bienvenida, fuentes locales y galería visual conservados.

Mapa geográfico real con MapLibre/OpenFreeMap y edificios 3D donde hay datos; cambio 2D/3D, recentrado, selección por clic, rutas y atribución visible. El adaptador Mapbox original permanece para integración futura con credenciales; no se hicieron pruebas en celulares.

Fase 2: búsqueda/autocompletado Photon, origen/destino/POI, recientes y Casa/Trabajo por sesión, hasta tres paradas, programación, puerta/entrada, preferencias, rutas alternativas OSRM, distancia/duración, categorías sandbox, cotización autoritativa MXN con desglose y caducidad. Confirmación local persistente, método de pago de prueba sin cobro, actividad y cancelación.

Servidor NestJS modular en loopback, SQLite para laboratorio local, validación de entradas/proveedores, pertenencia por clave de sesión, transacciones, idempotencia y retención. Demo geográfica explícita y reproducible; errores de proveedores reales no se ocultan con datos ficticios.

## Verificación real
- Aplicación: análisis estático limpio; 27 pruebas aprobadas y guard de producción omitido explícitamente en desarrollo. Guard ejecutado por separado: aprobado.
- Reservas: 9 pruebas aprobadas, repetidas después de la corrección específica de JavaScript.
- API: TypeScript compila; 12 pruebas aprobadas, incluida concurrencia HTTP, caducidad, aislamiento, idempotencia, persistencia y cancelación.
- Paquetes compartidos: análisis limpio; sistema visual con dos pruebas aprobadas en el bloque anterior.
- Build web debug generado y abierto en localhost.
- Photon y OSRM respondieron con resultados geográficos reales.
- Verificación manual completa: puntos elegidos en mapa → ruta vial → cotización del servidor → reserva local guardada por 48.42 MXN de prueba → recarga → misma reserva visible en Actividad.

## Errores corregidos
Intercepción de clics por iframe, registro de plugins web obsoleto en caché incremental, inicialización del SDK nativo en web y generación de claves con un desplazamiento de bits incompatible con JavaScript. También se corrigieron desbordamientos con texto ampliado y validación de reintentos/caducidad.

## Archivos y decisiones
Aplicación Flutter en apps/rider_mobile; componentes y adaptadores en packages/mobile; API y tests en services/api; scripts de arranque y CI; contratos, arquitectura, seguridad, pruebas y aceptación actualizados. El inventario completo está en docs/FILE_MANIFEST.txt dentro del ZIP.

Para arrancar de nuevo: pnpm install --frozen-lockfile y pnpm dev desde el proyecto, con Node 24, pnpm 12.6, Python 3 y el SDK Flutter existente. La instancia actual ya está corriendo. Los scripts no requieren Java, Xcode, Docker ni instalación global para probar web.

## Límites pendientes de proveedores/producción
La identidad sigue siendo demo: Apple, Google, SMS real y sesiones de servidor de producción necesitan configuración y credenciales. Las reservas son sandbox, sin conductores, disponibilidad real, tráfico, ETA de recogida, dispatch ni cobros. La arquitectura comercial PostgreSQL/PostGIS, auditoría, rendimiento medido y revisión legal no se presentan como terminados.

Mapas, búsquedas y rutas reales necesitan internet y servicios públicos disponibles. Las alturas sin atributos de OSM son orientativas. SQLite y x-nova-session son componentes de laboratorio local, no autenticación ni infraestructura comercial.

No se publicaron aplicaciones, no se desplegó infraestructura comercial y no se realizaron pagos reales. La matriz de aceptación y el alcance detallado están en ROADMAP.md y docs/PHASES_1_2_LOCALHOST.md. Las fases posteriores no fueron iniciadas.
