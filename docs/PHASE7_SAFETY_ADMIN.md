# FASE 7 · Seguridad y administración · 22 de diciembre de 2026

Bloque ejecutado sobre las fases 0–6. Alcance real en este entorno: incidencias de seguridad, soporte, auditoría y **NOVA Admin web en Next.js** (`apps/admin_web`) contra la API local, más una consola de administración dentro de la app Flutter. El acceso admin es una clave local única, no RBAC de producción.

## Funcionalidades implementadas

### API (`services/api/src/safety/`)
- **Incidencias**: categorías (seguridad, accidente, acoso, objeto perdido, pago, otro), severidad, descripción validada (10–1000), vínculo opcional a un viaje y verificación de que la sesión sea pasajero o conductor de ese viaje. Estados `OPEN → TRIAGED → RESOLVED/DISMISSED`. Aislamiento por propietario.
- **Soporte**: tickets con asunto y mensaje, hilo de hasta 30 mensajes (`user`/`support`), estados `OPEN/ANSWERED/CLOSED`, respuesta del usuario y cierre. Aislamiento por propietario.
- **Auditoría**: registro append-only de acciones de usuario y administrador con actor opaco, tipo de actor, acción, objetivo y metadatos mínimos (sin descripciones ni claves).
- **Administración local**: clave única `NOVA_ADMIN_KEY` (≥16 caracteres) por cabecera `x-nova-admin`, comparada en tiempo constante. Si no está configurada, falla cerrada (503); clave incorrecta (401). Listar/triar incidencias, responder/cerrar tickets, consultar auditoría y resumen.
- Cada mutación administrativa queda auditada; los estados finales de incidencia no se reabren.

### NOVA Admin web (`apps/admin_web`)
- Next.js 16 (App Router), TypeScript y Tailwind 4; cliente propio contra la API local.
- Acceso con `NOVA_ADMIN_KEY` guardada solo en `sessionStorage`; todas las peticiones usan `x-nova-admin` sobre loopback.
- Vistas: resumen operativo, incidencias con triaje/resolución/descarte, tickets con respuesta y cierre, conductores, pagos con conciliación del ledger, viajes y auditoría.
- CORS ampliado solo a `http://localhost:3000` y `http://127.0.0.1:3000`, además de los orígenes 8787 previos.
- Nuevos endpoints admin de solo lectura: `/admin/drivers`, `/admin/payments`, `/admin/trips`; `/admin/overview` agrega conductores, pagos y viajes.

### Aplicación Rider
- `SafetyScreen` (accesible desde el viaje): aviso de emergencia con el **911 como texto seleccionable** (nunca se simula una llamada), reporte de incidencia vinculado al viaje y tickets de soporte con hilo de respuesta.
- `AdminConsoleScreen` (desde el panel de cuenta): clave local, incidencias con «En revisión / Resolver / Descartar», tickets con respuesta y cierre, y auditoría reciente. Declara explícitamente que no es el panel Next.js ni RBAC de producción.

## Archivos creados

- `services/api/src/safety/{safety.service,safety.controller,safety.module}.ts`
- `services/api/test/safety.test.ts`
- `apps/rider_mobile/lib/features/safety/{safety_api,safety_screen,admin_console_screen}.dart`
- `apps/admin_web/` (Next.js): `app/{layout,page}.tsx`, `app/globals.css`, `lib/api.ts`, configuración y `package.json`
- `services/api/src/admin/{admin.controller,admin.module}.ts`
- `services/api/test/admin-http.test.ts`
- `apps/rider_mobile/test/safety_test.dart`
- `docs/PHASE7_SAFETY_ADMIN.md`
- `docs/PENDING_INTEGRATIONS.md`

## Archivos modificados

- `services/api/src/trips/trip.service.ts` (`roleInTrip` para validar participación)
- `services/api/src/{app,openapi}.ts`
- `.env.example` (`NOVA_SAFETY_DB_PATH`, `NOVA_ADMIN_KEY`)
- `apps/rider_mobile/lib/{main.dart,features/trips/trip_screen.dart}`
- `README.md`, `ROADMAP.md`, `TESTING.md`, `ARCHITECTURE.md`, `AGENTS.md`, `services/api/README.md`, `docs/FILE_MANIFEST.txt`

## Decisiones arquitectónicas

1. **Clave admin local, no un rol falso.** No hay identidad de producción; una clave única con comparación constante y fallo cerrado es honesta y no pretende ser JWT/RBAC.
2. **Auditoría sin datos personales.** Se guardan IDs y metadatos acotados; la descripción de una incidencia no se copia al registro de auditoría.
3. **Participación verificada.** Una incidencia con viaje solo puede crearla quien participa en él.
4. **Emergencia informativa.** La app muestra el número; no llama ni notifica servicios reales.
5. **Consola Flutter de laboratorio.** Next.js Admin requeriría otro stack y no se presenta como hecho.
6. **SQLite local** con retención manual pendiente; no se declara cifrado en reposo.

## Comandos ejecutados y resultados reales

| Comando | Resultado |
| --- | --- |
| `npm --prefix services/api test` | **45 aprobadas, 0 fallos** · `pnpm --filter @nova/admin-web build` ✓ compilado · verificado en navegador real: login por clave, resumen, «Resolver» incidencia y evento en Auditoría |
| `cd apps/rider_mobile && ../../scripts/flutter.sh test` | **45 aprobadas, 1 omitida** (guard) |
| `flutter analyze` en `rider_mobile` | `No issues found!` |
| `flutter test` en `navigation_engine` | 8 aprobadas (sin cambios en esta fase) |
| `python3 scripts/build_web.py` | `✓ Built build/web` |

## Pruebas añadidas

- API: validación de categoría/severidad/descripción, rol en viaje y aislamiento de incidencias; hilo de ticket, respuesta admin y cierre; rechazo de mensajes tras cierre; clave admin obligatoria y correcta; transiciones finales bloqueadas; resumen; auditoría con acciones esperadas y sin descripción sensible ni clave; fallo cerrado sin clave configurada.
- Flutter: pantalla de seguridad que reporta una incidencia vinculada al viaje y crea un ticket; consola admin que abre con clave, resuelve una incidencia y cierra un ticket.

## Errores encontrados y corregidos

- `ExpansionTile` dentro de una superficie con fondo propio disparaba la aserción de ink de `ListTile` → se sustituyó por un hilo de ticket visible con campo de respuesta.
- La consola no recargaba tras una acción admin porque `load()` se ignoraba con `busy=true` → se separó `_fetch()` de `load()` y `mutate()` recarga en línea.
- `List.last` no existe en TypeScript → índices explícitos en las pruebas.

## Limitaciones reales

- **NOVA Admin web existe y funciona en localhost:3000**, pero sin RBAC ni identidad de administrador real: usa una clave local compartida; sin cifrado en reposo.
- **Sin RBAC, JWT ni identidad real**: una clave compartida; sin gestión de usuarios ni permisos por rol.
- **Sin integración de soporte real** (correo, chat, notificaciones): los tickets viven en SQLite local.
- **Sin llamadas de emergencia**, compartir viaje, contactos de emergencia ni alertas por desviación.
- Auditoría local sin cadena de integridad a prueba de manipulación.
- Sin cifrado en reposo, sin retención automática de incidencias/tickets y sin exportación de reportes.
- La UI se verificó con pruebas de widgets, no de punta a punta en Chrome.
- Android no compilado; sin dispositivos físicos.

## Integraciones pendientes y credenciales

- Identidad y autorización reales (JWT, refresh rotation, RBAC) o proveedor.
- Next.js Admin y su autenticación.
- Proveedor de soporte/notificaciones y contactos de emergencia verificados.
- Cifrado de datos sensibles, retención y backups.
- Dispositivo físico y CI en GitHub.

## Estado de aceptación de fase 7

| Criterio | Estado |
| --- | --- |
| Seguridad básica de viaje | Parcial: PIN y aislamiento ya existían; ahora incidencias vinculadas al viaje |
| Verificación | ❌ Verificación de identidad real pendiente (solo demo) |
| Incidencias | ✅ API + UI local |
| Soporte | ✅ API + UI local; ❌ proveedor externo |
| Admin | ✅ Next.js local (`apps/admin_web`) + consola Flutter; ❌ RBAC/identidad de producción |
| Auditoría | ✅ Registro local de acciones admin/usuario |
| Reportes | Parcial: resumen de conteos; ❌ exportación |
| Pruebas | ✅ 43 API, 45 Flutter + guard, 8 navegación |

## Siguientes pasos

1. Revisar la consola y el flujo de incidencia/soporte en localhost.
2. Fase 8: ecosistema nativo (Live Activities, Dynamic Island, notificaciones de progreso) — limitado por el entorno sin dispositivo.
3. Antes de producción: identidad real, RBAC, Next.js Admin, cifrado, retención y auditoría a prueba de manipulación.
