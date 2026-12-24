# Validación final · localhost · 16 diciembre 2026

> **Actualización 21 dic 2026:** documento histórico del 16 dic. La verificación vigente (Mapbox Standard real en web e iOS simulador, fallback sin token, accesibilidad web y splash/icono iOS) está en [`PHASE_0_1_VERIFICATION.md`](PHASE_0_1_VERIFICATION.md).

## Aplicación
Flutter analyze: sin incidencias. Suite completa: 27 pruebas aprobadas, una omitida explícitamente por ser el guard que se ejecuta con APP_ENV=production. Las pruebas cubren autenticación/perfil/países, permisos, Home, búsqueda, favoritos, ruta, cotización, reintentos, confirmación y UI a texto200%. La suite de reservas contiene9pruebas. El guard production se verificó aparte:1aprobada. Paquete visual:2pruebas aprobadas y análisis limpio. MapEngine: análisis limpio.

## API
TypeScript compila;12pruebas aprobadas. Incluyen API HTTP real, seis confirmaciones concurrentes/idempotentes, aislamiento por sesión, expiración, persistencia tras reinicioSQLite, cancelación, retención y validación de proveedores. Photon devolvió5resultados reales para Paseo de Montejo. OSRM devolvió dos rutas reales:6616m/554s/232puntos y8587m/703s/201puntos; synthetic=false. No se ejecutaron pagos ni solicitudes a conductores.

## Navegador
Cartografía real y edificios3D observados en localhost, sin errores de inicio tras correcciones. Recarga restaura sesión. Search abre el planificador y los clics ya no pasan al iframe. Escenario demo explícito permitió seleccionar Centro/Norte y obtener cotización del servidor de137.05MXN para6.6km/17min (datos sintéticos, sin tráfico).

Durante la confirmación manual se detectó una diferencia JavaScript de Random.nextInt(1<<32); se sustituyó por16bytes aleatorios y se movió la preparación al bloque try/finally para no dejar el botón bloqueado. Se repite la prueba de reservas y se recompila después de este cambio. Después del cambio, las 9 pruebas de reservas volvieron a pasar y se reconstruyó el build completo sin caché obsoleto. La confirmación real en navegador terminó correctamente: reserva local guardada por 48.42 MXN de prueba. Al recargar y abrir Actividad, apareció la misma reserva confirmada, sin duplicados ni cobro.

## Correcciones de integración
- No inicializar Mapbox nativo desde navegador.
- PointerInterceptor en paneles y controles sobre iframe.
- Invalidar únicamente caché generado .dart_tool/flutter_build para regenerar el registrante de plugins web; las compilaciones incrementales anteriores omitían plugins nuevos. Registración PointerInterceptorWeb/SharedPreferencesPlugin comprobada en build final.
- Reintentos congelan cotización, notas y clave; servidor detecta conflictos y no duplica reservas.
- Límites/caché/upstream, retención y eliminación de rutas transitorias revisados por agente independiente.

## Límites
No se ejecutan celulares por instrucción del usuario. No hay certificación de producción, benchmarkFPS, identidad comercial, MapboxStandard con token, disponibilidad real de conductores, tráfico, dispatch ni pagos. Las reservas son locales sandbox y la identidad es demo. La cartografía/búsqueda/ruta reales necesitan internet y servicios públicos disponibles.

La CI está preparada, no ejecutada en GitHub. Código y controles del laboratorio no deben exponerse como servidor público.

## Cierre
Flujo navegador → mapa → ruta OSRM → cotización de servidor → confirmación SQLite → recarga → Actividad verificado de extremo a extremo. La instancia queda abierta para revisión del usuario en http://127.0.0.1:8787, con API en 8788.
