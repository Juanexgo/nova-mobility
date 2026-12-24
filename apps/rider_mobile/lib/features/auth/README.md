# Autenticación de fase 1

`AuthController` es un simulador local explícito, no un proveedor de identidad. El código `246810` se muestra en la interfaz demo; no se envían SMS, no se cobran mensajes y no se generan credenciales de servidor.

La demo requiere debug/profile, `APP_ENV` distinto de `production` y `DEMO_MODE=true`. Un build release la bloquea aunque una definición solicite activarla. Las sesiones guardadas tienen una marca demo y expiran tras un día; no son JWT ni autorizan APIs. Un temporizador invalida la sesión al vencer y `refreshSessionValidity()` comprueba de nuevo al regresar la app a primer plano.

El adaptador local mantiene cinco solicitudes por ventana de 15 minutos, 60 segundos entre envíos, OTP con vigencia de cinco minutos y cinco intentos. Estos límites sirven para validar UX y se reinician al reiniciar el proceso. En producción deben imponerse en el servidor/proveedor, por identidad, dispositivo y origen de red; nunca confiar en el cliente.

`SessionStore` permite sustituir Flutter Secure Storage en pruebas. El almacenamiento real usa Keychain/almacenamiento protegido de plataforma mediante el plugin oficial. Registro solo avanza después de guardar la sesión y cerrar sesión solo confirma después de eliminarla.

Integración futura: implementar verificación del proveedor en backend, tokens cortos, rotación de refresh tokens con detección de reutilización y revocación; Apple/Google requieren credenciales y validación del emisor, audiencia y nonce en servidor. No se ha simulado ninguna integración externa.

## Revisión para localhost y fase 2

El selector usa `supportedCountries`: México +52, Estados Unidos +1 y España +34. La validación es estructural por país y no verifica titularidad; el reenvío conserva la selección. `requestOtp` recibe `countryDialCode` opcional (por defecto +52).

Cada perfil local incorpora `NovaSession.id`, 128 bits aleatorios representados en hexadecimal. Persiste entre recargas; los perfiles de fase 1 sin ID migran una sola vez antes de abrir sesión. El identificador se usa únicamente para separar datos de la API sandbox de localhost. No es JWT, credencial ni autorización apta para producción, y nunca se deriva del teléfono.

`AccountPanel` permite editar nombre/apellidos con validación y persistencia, cambiar tema y cerrar sesión. La edición mantiene ID y caducidad originales; no extiende la sesión. Una escritura fallida conserva el perfil anterior. El cierre elimina el perfil local, pero no borra automáticamente las reservas de la API local; esas reservas son datos sandbox del servidor.
