# Modelo de amenazas inicial

Activos actuales: perfil demo local y permisos de ubicación. Fronteras: app → almacenamiento seguro SO; app → permisos SO; app → Mapbox con token público. No existe backend ni dinero en este bloque.

| Amenaza | Control actual | Pendiente antes de usuarios reales |
| --- | --- | --- |
| Demo confundida con identidad | Etiqueta visible, OTP público, bloqueo release/production | Proveedor verificado y pruebas de build firmado |
| Robo de sesión | FlutterSecureStorage, caducidad activa/al reanudar y cierre local | Tokens backend de corta vida, refresh rotation y revocación |
| Abuso OTP | Límites locales solo para experiencia demo | Rate limits servidor/proveedor, controles por IP/dispositivo, antifraude |
| Exposición ubicación | Permiso primer plano, sin historial/telemetría GPS | Autorización por recurso, retención y controles administrativos |
| Token Mapbox abusado | Configuración pública externa, sin secretos | Restricciones/cuotas del proveedor y alertas |
| Datos sensibles en pruebas | Solicitar datos sintéticos; sin logs de OTP/perfil | Política formal de privacidad y retención |

No se declara cumplimiento normativo. Referencias de diseño: OWASP MASVS y API Security; auditoría pendiente. No hay backups de datos personales en servidor porque no existe almacenamiento servidor en esta fase. El repositorio fuente requiere backup/remoto autorizado posteriormente.
