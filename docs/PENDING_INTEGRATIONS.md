# Pendientes de integración · estado al 22 de diciembre de 2026

Este documento reúne **todo lo que sigue pendiente** después de las fases 0–7. No marca como terminado nada que no se haya implementado y verificado: cada fila explica qué bloquea el cierre y qué se hizo mientras tanto.

## Cómo leer esta lista

- **Bloqueado por entorno/credenciales/dispositivo**: no puede cerrarse con código en este Mac y esta sesión.
- **Parcial implementado**: existe una versión local verificable, pero no la integración de producción.

## Fase 0/1 · base, experiencia Rider y cartografía

| Pendiente | Bloqueado por | Para cerrarlo | Estado local |
| --- | --- | --- | --- |
| Token Mapbox de producción con restricciones de URL/plataforma y gestión de secretos | Credenciales del usuario y política de secretos | Crear token restringido y pasarlo por entorno/CI | Se validó un token público por variable de entorno; nunca se guardó en el repo. Este build de localhost usa el fallback MapLibre/OpenFreeMap porque el token no está en el entorno |
| SMS/OTP real, Sign in with Apple, Google Sign-In | Cuentas y credenciales de proveedor | Contratar/configurar Firebase/Auth0/Twilio y credenciales de plataforma | Autenticación demo explícita con OTP fijo `246810`, bloqueada en producción |
| VoiceOver/TalkBack y auditoría nativa | Dispositivo físico | Probar en iPhone/Android con lector real | Árbol AX de Chrome, pruebas de semántica y contraste WCAG AA verificados |
| Build y pruebas Android | Android SDK cmdline-tools/emulador ausentes | Instalar SDK (fuera de este permiso) | Solo iOS simulador y web |
| Pruebas en dispositivo físico (keychain/keystore, rendimiento) | Dispositivo | Conectar equipo y medir | Simulador iOS y navegador |
| CI en GitHub Actions | No hay ejecución de Actions en local; sin push | Ejecutar los workflows al subir | Workflows preparados; mismos comandos ejecutados localmente |
| Goldens con baseline aprobado | Sin baseline acordado; render depende de plataforma | Definir plataforma de referencia y aprobar | Pruebas de widgets y de contraste |
| Maestro mobile E2E | `maestro` no instalado | Instalarlo y aprobar | Pruebas de integración iOS de Mapbox |
| Perfilado FPS/batería/arranque/memoria | Dispositivo y herramientas nativas | Medir en equipos representativos | Sin métricas declaradas |

## Fase 2 · reservas

| Pendiente | Bloqueado por | Para cerrarlo |
| --- | --- | --- |
| PostgreSQL/PostGIS + Prisma | Decisión de infraestructura y Docker/servicio | Desplegar base y migrar |
| Redis/caché compartida | Infraestructura | Servicio Redis |
| SLA/contrato de Photon, OSRM y OpenFreeMap | Proveedor comercial | Contratar o alojar propios |
| Disputas de reservas y reembolsos reales | Procesador de pagos | Fase 5 con proveedor |

## Fase 3 · NOVA Driver

| Pendiente | Bloqueado por | Para cerrarlo |
| --- | --- | --- |
| Verificación real de identidad, licencia, seguro y vehículo | Proveedor KYC y autoridad | Integrar proveedor autorizado |
| Cuenta bancaria vinculada | Proveedor de pagos | Verificación con Stripe/plataforma compatible |
| Documentos reales | Requisitos legales y almacenamiento seguro | Flujo de carga cifrado |
| Driver app separada (`driver_mobile`) | Alcance; hoy Driver vive dentro de Rider | Crear la app cuando se apruebe |

## Fase 4 · movilidad en tiempo real

| Pendiente | Bloqueado por | Para cerrarlo | Estado local |
| --- | --- | --- | --- |
| Redis/broker y WebSockets multi-proceso | Infraestructura | Añadir Redis y despliegue | Hub en proceso, un solo proceso |
| GPS/ubicación del conductor en streaming | Permisos y dispositivo; la app de prueba no publica GPS | Integrar ubicación y consentimiento | Ranking con reparto equilibrado; distancia si se publica ubicación |
| Chat, compartir viaje, botón de emergencia | Diseño nativo y proveedor | Implementar en fases posteriores | Incidencias de seguridad locales en fase 7 |
| Despacho comercial y disponibilidad real | Operación y conductores reales | Fase de operación |
| Identidad/JWT de producción | Proveedor de auth | Sustituir `x-nova-session` |
| E2E Rider↔Driver en Chrome | Requiere automatización larga del flujo | Playwright/Maestro | API real con HTTP/WS y pruebas de widgets |

## Fase 5 · pagos y Balance

| Pendiente | Bloqueado por | Para cerrarlo | Estado local |
| --- | --- | --- | --- |
| Stripe sandbox (claves, PaymentIntents, webhooks firmados) | Credenciales Stripe | Configurar cuenta de prueba | Proveedor sandbox explícito, no una imitación de Stripe |
| Apple Pay / Google Pay | Cuentas, entitlements y dispositivo | Configuración nativa | No integrado |
| Disputas, conciliación con proveedor, reembolsos reales | Proveedor de pagos | Integración completa | Estados y asientos locales |
| Liquidaciones bancarias | Proveedor compatible con México y cuenta verificada | Integrar payouts | Liquidación contable sandbox |
| Revisión fiscal/legal | Asesoría | Evaluación regulatoria | Tarifas ilustrativas, no fiscales |

## Fase 6 · navegación avanzada

| Pendiente | Bloqueado por | Para cerrarlo | Estado local |
| --- | --- | --- | --- |
| Mapbox Navigation SDK nativo | Dependencias nativas y validación en dispositivo | Integrar SDK oficial | Núcleo Dart propio |
| Voz/TTS | SDK/dispositivo | Integrar TTS nativo | Instrucciones de texto |
| Mapas offline | Licencias y SDK nativo | Configurar almacenamiento permitido | No implementado |
| Vehículos 3D, carriles, tráfico, CarPlay/Android Auto | SDK, datos y aprobación de plataformas | Fases posteriores |
| GPS real y map matching en dispositivo | Dispositivo y permisos | Probar en campo | Kalman con mejora medida en pista sintética |
| Recálculo con proveedor de ruteo | Servicio de ruteo desde desvío | Integrar OSRM/Mapbox Directions | Recálculo sobre la cola de la ruta |

## Fase 7 · seguridad y administración

| Pendiente | Bloqueado por | Para cerrarlo | Estado local |
| --- | --- | --- | --- |
| NOVA Admin Next.js | Autenticación de administrador real | Sustituir la clave local por identidad/RBAC | ✅ `apps/admin_web` con Next.js 16 + Tailwind en localhost:3000 |
| RBAC/JWT e identidad de administrador | Proveedor de auth | Roles y permisos reales | Clave local única, falla cerrada; panel web y consola Flutter la usan |
| Proveedor de soporte/notificaciones | Cuenta externa | Integrar correo/chat/push | Tickets en SQLite |
| Llamada de emergencia y contactos | Regulación y integración | Evaluar operador y jurisdicción | Se muestra el 911, no se llama |
| Cifrado en reposo, retención y auditoría a prueba de manipulación | Infraestructura | Cifrado, políticas y cadena de hashes | Auditoría local sin PII de texto libre |
| Exportación de reportes | Alcance | Añadir reportes/CSV con control de acceso | Resumen de conteos |

## Fases 8/9 · nativo y producción

| Pendiente | Bloqueado por | Para cerrarlo | Estado local |
| --- | --- | --- | --- |
| Live Activities / Dynamic Island | Validación visual en dispositivo | Capturar la isla y la pantalla de bloqueo | ◐ Live Activity iOS implementada y verificada funcionalmente en simulador; Dynamic Island sin captura visual (`docs/PHASE8_NATIVE.md`) |
| Notificaciones de progreso Android | Android SDK/emulador | Compilar y probar | ❌ No implementado |
| CarPlay / Android Auto | Entitlements y SDK de navegación | Aprobación de plataformas | ❌ No implementado |
| Push APNs/FCM | Cuentas y claves | Configurar proveedor | ❌ No implementado |
| Docker build/run | Daemon de Docker no disponible en la sesión | Iniciar Docker | Compose validado, no ejecutado |
| Prueba de carga k6 | k6 no instalado | Instalar y ejecutar | Script en `tests/load/smoke.js` |
| OpenTelemetry/Grafana/alertas | Backend de observabilidad | Desplegar y conectar | `/metrics` y logs JSON básicos |
| Builds firmadas y beta | Certificados y cuentas | Firma y distribución | ❌ Pendiente |
| AWS/Terraform/despliegue | Credenciales y autorización de costos | Infraestructura real | ❌ Pendiente |
| Auditoría de seguridad externa y revisión legal | Terceros | Contratar | ❌ Pendiente |

## Lo que no se puede cerrar en esta sesión

Los pendientes dependen de **credenciales de terceros** (Mapbox de producción, Stripe, auth, soporte), **dispositivos físicos**, **SDK/entornos nativos** (Android, Navigation SDK) o **infraestructura** (PostgreSQL/PostGIS, Redis, CI/GitHub). No se sustituyen por simulaciones presentadas como reales.
