# Contratos de fase 1
openapi.yaml es una propuesta versionable, no una API operativa ni documentación de un servidor existente. Incluye autenticación, perfil y sesiones para el backend futuro. No generar clientes contra un servidor ficticio. Dio está disponible para integrar el adaptador real cuando se apruebe proveedor/servidor; hoy el flujo utiliza explícitamente AuthController demo local.

Antes de integrar: verificar token del proveedor en servidor, idempotencia de verificación, límites OTP, errores sin enumeración de cuenta, rotación/reutilización/revocación de refresh tokens y autorización por recurso. No enviar código demo a producción.
