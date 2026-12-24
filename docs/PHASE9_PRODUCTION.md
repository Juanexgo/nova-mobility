# FASE 9 · Preparación para producción (parcial verificable) · 22 de diciembre de 2026

Bloque ejecutado sobre las fases 0–7. Se implementaron y verificaron las piezas de preparación que este entorno permite: **observabilidad básica, copias de seguridad con integridad, configuración de contenedor validada y perfil de carga**. **No** se hicieron builds firmadas, beta, despliegue en AWS, Terraform, piloto ni revisión legal: requieren cuentas, credenciales y operación real.

## Implementado y verificado

### Observabilidad de la API
- Middleware de **request ID**: acepta `x-request-id` solo si cumple `[A-Za-z0-9._:-]{8,64}`; si no, genera un UUID y lo devuelve en la respuesta.
- **Log de acceso JSON** con método, ruta sin query, estado, duración y request ID. Nunca registra cabeceras, cuerpos, sesión, coordenadas ni tokens.
- **Métricas en proceso** (`src/observability/metrics.ts`) expuestas en `GET /metrics` con formato Prometheus: contadores por método/estado, suma y conteo de duración, uptime. Sin etiquetas con datos del usuario.
- Prueba real que verifica el ID válido/generado y que las métricas no contienen búsqueda, sesión ni request IDs.

### Copias de seguridad y recuperación
- `scripts/backup_local.py`: copia con la **API de backup online de SQLite** (segura con la API en marcha), verifica `PRAGMA integrity_check` de cada copia, calcula SHA-256, cuenta tablas/filas y escribe un manifiesto JSON. No copia WAL/SHM.
- Ejecutado sobre las 5 bases reales (`nova`, `driver`, `trips`, `payments`, `safety`): copia creada, integridad verificada.
- Restauración documentada: detener la API, copiar cada archivo a su ruta original y reiniciar.
- Prueba con `unittest` en directorio temporal (copia de bases anidadas, filas preservadas, manifiesto, fallo claro si no hay origen).

### Configuración de despliegue y carga
- `infrastructure/docker/Dockerfile.api` (imagen local de la API) y `infrastructure/docker/compose.yaml` (API + web, solo loopback, volumen de datos). **Validados con `docker compose config`**, no ejecutados: el daemon de Docker no está disponible en esta sesión.
- `tests/load/smoke.js` (k6): umbrales de error y p95, health, métricas y rechazo sin sesión. **No ejecutado**: k6 no está instalado.
- Se comprobó que PostgreSQL 18.3 y Redis 8.8 existen en el Mac, pero la API sigue en SQLite y el hub de eventos en proceso; migrarlos es un trabajo pendiente, no algo hecho.

## Pendiente (no completado)

| Elemento | Bloqueo |
| --- | --- |
| Build firmada iOS/Android | Certificados, perfiles, keystore y cuentas |
| Distribución beta (TestFlight/Play) | Cuentas de desarrollador y revisión |
| AWS/Terraform/despliegue | Credenciales y autorización de costos |
| OpenTelemetry/Grafana/alertas | Backend de observabilidad externo |
| Prueba de carga real | k6 y daemon/entorno estable |
| Docker build/run | Daemon de Docker no disponible |
| PostgreSQL/PostGIS/Redis en la API | Migración del dominio desde SQLite |
| Backups automáticos y recuperación ante desastres | Programación, almacenamiento externo y política |
| Auditoría de seguridad externa y revisión legal | Terceros |
| CI en GitHub | No se ejecutó Actions en esta sesión |

## Comandos ejecutados y resultados reales

| Comando | Resultado |
| --- | --- |
| `npm --prefix services/api test` | **44 aprobadas, 0 fallos** (43 + observabilidad) |
| `python3 tests/scripts/backup_local_test.py` | **2 aprobadas** |
| `python3 scripts/backup_local.py --source services/api/work --destination <temp>` | 5 bases copiadas, integridad verificada |
| `docker compose -f infrastructure/docker/compose.yaml config` | Configuración válida |
| `docker compose up` / `docker build` | ❌ No ejecutado: daemon no disponible |
| `k6 run tests/load/smoke.js` | ❌ No ejecutado: k6 no instalado |
| `flutter test` en `rider_mobile` | 45 aprobadas + 1 guard |
| `flutter analyze` | `No issues found!` |
| `flutter build web` | `✓ Built` |

## Decisiones

1. **Métricas sin etiquetas de usuario** para no convertir la observabilidad en una fuga de coordenadas o identidad.
2. **Backup con la API de SQLite**, no copia de archivos, para evitar copias inconsistentes con WAL.
3. **Compose sin PostgreSQL/Redis** mientras la app no los use: no se presenta una arquitectura que no está conectada.
4. **La imagen Docker no se declara probada**; solo la sintaxis del compose está validada.
5. **Nada de secretos en imágenes ni en el repositorio.**

## Limitaciones

- El log de acceso se escribe en stdout; no hay rotación, agregación ni retención configurada.
- Las métricas viven en memoria y se pierden al reiniciar; no hay endpoint de scraping autenticado (solo loopback).
- Los backups son locales y no cifrados; el manifiesto no es a prueba de manipulación.
- Sin CI ejecutada ni mediciones de carga/rendimiento.
- Sin certificados, cuentas ni infraestructura de producción.

## Siguientes pasos

1. Ejecutar `k6` y el build Docker cuando haya daemon y herramienta disponibles.
2. Migrar el dominio a PostgreSQL/PostGIS y Redis con pruebas de integración.
3. Configurar OpenTelemetry, alertas y retención de logs.
4. Firmar builds, abrir beta cerrada y ejecutar un piloto controlado en Mérida con revisión legal.
