# Roadmap y aceptación

Verificación PHASE 0/1 del 21 diciembre 2026 (segunda pasada): análisis limpio en los tres paquetes Flutter; 35+1 pruebas Rider (35 aprobadas y 1 guard omitido en la suite, ejecutado aparte y aprobado), 3 de design system (incluye contraste WCAG AA), 4 del puente web, 24 de API y 1 prueba de integración iOS. Se verificaron con evidencia real: Mapbox Standard en Chrome y en simulador iOS, fallback MapLibre/OpenFreeMap sin token en Chrome, árbol AX de Chrome sin controles sin nombre, y splash/icono/Welcome en simulador iOS. Siguen pendientes VoiceOver/TalkBack en dispositivo físico, build Android (falta cmdline-tools), auth real y CI en GitHub. Detalle, límites y evidencia en `docs/PHASE_0_1_VERIFICATION.md` y `docs/evidence/2026-12-21/`.

El usuario autorizó fase2 y validación exclusiva en localhost el16diciembre2026. Se reemplaza el bloqueo anterior de fase2; no se inician fases3–9.

| Fase | Estado |
| --- | --- |
| 0 | Base creada; herramientas web disponibles; restricciones nativas conservadas en diagnóstico |
| 1 | Experiencia web implementada e integrada; demo de identidad explícita; integraciones comerciales externas pendientes |
| 2 | Planificación/reservas sandbox implementadas con API local, rutas/geocodificación reales y fixtures explícitos |
| 3 | NOVA Driver en laboratorio: expediente demo, vehículo, documentos sintéticos, revisión simulada, disponibilidad con vigencia, solicitudes sintéticas, ganancias y preferencias |
| 4 | Movilidad en tiempo real sandbox: motor de tarifas único, dispatch determinista, máquina de estados de viaje, PIN, WebSocket de eventos, viaje Rider ↔ Driver y ganancia sintética al completar. Sin GPS de conductor, tráfico ni cobro |
| 5 | Pagos sandbox y NOVA Balance: un pago por viaje, captura tras completar, ledger de doble partida idempotente, reembolso sandbox, saldo/movimientos y liquidación local. Sin Stripe, Apple/Google Pay ni transferencias |
| 6 | Navegación avanzada **parcial**: núcleo de navegación en Dart (map matching, progreso, instrucciones, Kalman medido, cámara) y simulación en la app del conductor. **Pendientes:** Mapbox Navigation SDK, voz, offline, vehículos 3D, GPS real |
| 7 | Seguridad y administración **parcial**: incidencias, soporte, auditoría, consola admin local Flutter y **NOVA Admin web en Next.js** (`apps/admin_web`, puerto 3000) con resumen, incidencias, tickets, conductores, pagos, viajes y auditoría. **Pendientes:** RBAC/identidad real, proveedor de soporte, cifrado/retención |
| 8 | Ecosistema nativo **parcial**: Live Activity iOS del viaje activo implementada con extensión WidgetKit propia y verificada funcionalmente en simulador (Dynamic Island sin captura visual). **Pendientes:** notificaciones Android, CarPlay, Android Auto, push, biometría y pagos nativos. Ver `docs/PHASE8_NATIVE.md` |
| 9 | Producción **parcial verificable**: observabilidad `/metrics` + request ID + log sin datos privados, backup/restore con integridad, compose validado y script k6. **Pendientes:** daemon Docker, k6, Postgres/Redis, OpenTelemetry, builds firmadas, beta, AWS y revisión legal. Ver `docs/PHASE9_PRODUCTION.md` |

## Criterios de fase1 adaptados a navegador

| Criterio | Evidencia / límite |
| --- | --- |
| Ejecutable y mantenible | Flutterwebdebug, app+design_system+map_engine y API modular; scripts de desarrollo local |
| Diseño, icono, splash, galería | Recursos propios y fuentes OFL; galería probada en claro/oscuro con texto 200%; icono visible en SpringBoard y splash nativo obsidiana + N blanca capturados en video/fotogramas del simulador iOS (`docs/evidence/2026-12-21/`); Android sin build |
| Welcome/navegación/auth/OTP/registro | Flujo conectado probado en Chrome y Welcome verificado en simulador iOS; demo fijo 246810; country MX/US/ES; Apple/Google/SMS real pendientes |
| Sesión persistente | SecureStorage, ID estable, migración, expiración activa/resume y recarga web observada |
| Permisos | Foreground del navegador, rechazo/manual en tests; nunca ubicación background |
| Mapa 3D/2D | Mapbox Standard real verificado en Chrome (token público, 22 teselas, 0 fallos, 2D↔3D y tema claro/oscuro) y en simulador iOS (integration test + captura). Sin token, MapLibre/OpenFreeMap 3D oscuro verificado en Chrome. Alturas OSM orientativas; no probado en dispositivo físico |
| Panel/barra dinámica | Expandible/ocultable; protección de clics sobre iframe para controles Flutter |
| Temas, accesibilidad/Safe Areas | Temas persistentes; texto 200%; árbol AX de Chrome sin controles sin nombre; `Buscar destino` como botón y nombre único 2D/3D; contraste WCAG AA en tokens con prueba (primario oscuro `#60A5FA`, éxito oscuro `#4ADE80`). **VoiceOver/TalkBack en dispositivo físico y auditoría nativa pendientes** |
| Análisis/tests/build/documentación | Analyze limpio en 3 paquetes; 35+1 Rider, 3 design system, 4 puente web, 24 API, 1 integración iOS; builds web (con y sin token) e iOS simulador correctos; documentación y manifiesto actualizados |

## Criterios de fase2

| Criterio | Implementación |
| --- | --- |
| Geocodificación/autocompletado | Photon real con límites/caché/timeout y consulta centrada/región Mérida; demo explícito |
| Origen/destino/POI/mapa | Búsqueda, sugerencias, coordenadas y clic cartográfico; validación de zona |
| Favoritos/recientes | Persistencia por sesión; Casa/Trabajo; pruebas de aislamiento/recarga |
| Paradas/programación/entrada | Hasta3paradas, fecha5min–30días, notas de puerta/preferencias |
| Ruta/alternativas/distancia/duración | OSRM real y geometría de carretera; alternativas si existen; sin tráfico real ni ETA de conductor |
| Categorías | Go/Comfort/XL sandbox, precio/capacidad/características; Black/Electric/Pet no disponibles |
| Cotización | Servidor, MXN entero, desglose/versionado/TTL; pruebas de caducidad y pertenencia |
| Confirmación | Reserva sandbox persistente; método de prueba sin cobro, idempotencia, actividad y cancelación |
| Reintentos/concurrencia | Manejo de red y payload de reintento congelado; tests de múltiples confirmaciones sin duplicar |
| Recarga | Sesión web y reservas SQLite sobreviven a recarga/reinicio; evidencia en informe final |

## Criterios de fase 4

| Criterio | Implementación |
| --- | --- |
| Dispatch | Ranking determinista por distancia (si hay ubicación), equilibrio por viajes recientes y orden estable; oferta única, expiración y reoferta |
| Pricing | Motor único con base/distancia/tiempo/categoría/demanda/peaje/promoción/impuesto/comisión configurable, enteros MXN y desglose que suma el total |
| Trips y estados | Máquina de estados autoritativa en servidor, transiciones rechazadas fuera de orden, historial, cancelación y caducidad |
| Seguridad del viaje | PIN derivado con HMAC, visible solo al pasajero, límite de intentos, aislamiento por sesión, una oferta y un viaje activo |
| WebSockets | Canal autenticado local, solo eventos, secuencia para deduplicar, reconexión con backoff, límite de conexiones/mensajes/tamaño y origen |
| Viaje entre apps | Oferta en NOVA Driver, aceptación, ruta al pasajero, verificación, inicio y fin con ganancia sintética en el panel del conductor |
| Pruebas | 34 de API (incluye HTTP real y WS real) y 40 Flutter + guard; ver detalle en `docs/PHASE4_DISPATCH.md` |

## Criterios de fase 5

| Criterio | Implementación |
| --- | --- |
| Importe autoritativo | Tomado del viaje del servidor; se ignoran importes del cliente |
| Ciclo de pago | Estados de pago, autorización simulada/pendiente, captura solo de viaje completado, cancelación y reembolso con reversión |
| Stripe sandbox | **Pendiente de credenciales.** Se implementó un proveedor sandbox explícito, no una imitación de Stripe |
| Apple Pay / Google Pay / tarjetas | **No integrados**; requieren cuentas, configuración nativa y dispositivos |
| Ledger | Doble partida balanceada, idempotencia por referencia, saldos y conciliación |
| Liquidaciones | Solicitud sandbox con idempotencia y validación de saldo; **sin banco ni transferencia** |
| NOVA Balance | Saldo disponible/pendiente, movimientos y liquidaciones en API y panel del conductor |
| Pruebas | 39 de API y 42 Flutter + guard; ver `docs/PHASE5_PAYMENTS.md` |

## Criterios de fase 6

| Criterio | Estado |
| --- | --- |
| Mapbox Navigation SDK | ❌ No integrado (requiere dependencias nativas y validación en dispositivo) |
| Voz / TTS | ❌ Pendiente |
| GPS smoothing | ✅ Núcleo Kalman con mejora de RMS medida en pruebas; ❌ no conectado a GPS real |
| Map matching | ✅ Proyección sobre la ruta con pruebas |
| Cámara dinámica | ✅ Parámetros por velocidad y estado; enlace nativo pendiente |
| Carriles / tráfico | ❌ OSRM no aporta esos datos |
| Recálculo | ✅ En la simulación sobre la cola de la ruta; ❌ sin proveedor de ruteo desde desvío |
| Vehículos 3D / offline | ❌ Pendientes |
| Simulación de recorridos | ✅ Pantalla con progreso, pausa, desvío y recálculo |
| Pruebas | 8 del núcleo de navegación, 43 Flutter + guard, 39 API |

## Criterios de fase 7

| Criterio | Estado |
| --- | --- |
| Seguridad de viaje | Parcial: PIN y aislamiento previos + incidencias vinculadas al viaje |
| Verificación de identidad | ❌ Solo demo |
| Incidencias | ✅ API + pantalla Rider |
| Soporte | ✅ Local (tickets e hilo); ❌ proveedor externo |
| Admin | ✅ Consola web Next.js local en `apps/admin_web` + consola Flutter dentro de la app; ❌ RBAC/identidad de administrador de producción |
| Auditoría | ✅ Registro local de acciones con metadatos mínimos |
| Reportes | Parcial: conteos; ❌ exportación |
| Pruebas | 43 API, 45 Flutter + guard, 8 navegación |

La aprobación visual/comercial del usuario sigue siendo necesaria para evolucionar de laboratorio local a producto operativo. No se equipara reserva sandbox con disponibilidad de conductores.
