# Seguridad y privacidad

Estado: base de desarrollo; sin certificación, auditoría externa ni declaración de cumplimiento regulatorio.

## Límite de confianza

La demo no verifica identidad. Debe estar prohibida en builds release y en entorno de producción. No enviar SMS, procesar dinero ni conceder permisos de backend usando esta sesión. Apple y Google solo pueden presentarse como integraciones disponibles cuando existan sus SDK, credenciales y configuración reales.

El backend futuro será autoritativo. Debe validar proveedor, audiencia, emisor y expiración; aplicar RBAC y autorización por recurso. El contrato propuesto no implica controles de servidor implementados.

## Datos y secretos

Conservar sesiones nativas en Keychain/almacenamiento seguro. La persistencia de navegador no ofrece las mismas garantías que Keychain y requiere evaluación específica antes de producción. Nunca almacenar OTP, tokens privados Mapbox, PAN ni CVV en logs o Git. Usar secretos de CI y configuraciones locales ignoradas por Git. Los tokens públicos cartográficos deben limitarse según capacidades del proveedor.

Solicitar ubicación en primer plano después de explicación contextual. No guardar historial de coordenadas en esta fase. Denegación o permisos restringidos deben permitir continuar mediante selección manual. Eliminar la sesión local al cerrar sesión; la revocación remota requiere servidor.

## Riesgos y controles pendientes de producción

| Riesgo | Control exigido |
| --- | --- |
| Abuso OTP y costo SMS | Rate limiting servidor/proveedor por identidad, dispositivo e IP; cuotas y alertas |
| Reutilización de refresh token | Rotación atómica, familia de tokens y revocación |
| Acceso a datos ajenos | Autorización por recurso y pruebas BOLA |
| Filtración de ubicación | Minimización, autorización de canales y retención definida |
| Secretos en binarios o repositorio | Escaneo y gestión de secretos de infraestructura |
| Pérdida de datos | Backups cifrados y restauración probada al implementar persistencia de servidor |

Antes del piloto: threat model completo, política de retención, respuesta a incidentes, accesos de mínimo privilegio, recuperación y revisión legal/operativa. Usar OWASP MASVS, ASVS y API Security como referencias de evaluación. No realizar rastreo no autorizado ni grabaciones ocultas.

## Reportar problemas

No publicar información sensible en issues. El canal privado operativo aún debe definirse antes de una beta externa. En desarrollo, comunicar el hallazgo al responsable del proyecto por un canal privado acordado y revocar cualquier secreto expuesto.

## Localhost fase2
La API NestJS solo escucha127.0.0.1:8788; rechaza APP_ENV/NODE_ENV production y orígenes diferentes a los dos localhost autorizados. Se limita tamaño/frecuencia y se validan coordenadas/importes/rutas externas. La clave x-nova-session es partición de laboratorio, no acredita identidad. No publicar el servicio en red ni reutilizar su contrato demo como autorización comercial.

Ver services/api/README.md para retención y docs/PHASE2_REVIEW.md para revisión de pertenencia, TTL, idempotencia, límites upstream y purge. Consultaslive revelan consulta/coordenadas a Photon/OSRM públicos; mapa revela zona consultada a OpenFreeMap. UI avisa y usa datos de prueba. No se solicita información bancaria ni se hace dispatch/cobro.
