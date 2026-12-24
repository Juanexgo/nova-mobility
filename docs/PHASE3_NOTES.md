# NOVA Driver y cierre práctico del entorno web

> **Actualización 21 dic 2026:** documento histórico de su bloque. La verificación vigente (Mapbox Standard real en web e iOS simulador, fallback sin token, accesibilidad web y splash/icono iOS) está en [`PHASE_0_1_VERIFICATION.md`](PHASE_0_1_VERIFICATION.md). El token público de Mapbox ya se aportó por variable de entorno para esa verificación; auth real y build Android siguen pendientes.

El usuario autorizó implementar la fase 3 y continuar probando en localhost, sin celulares. Se conserva el límite de laboratorio: no hay cobros, despacho de pasajeros ni verificación real de identidad. Las funciones de proveedores externos sin credenciales no pueden presentarse como operativas.

## Pantalla de conexiones y datos locales

`IntegrationStatusScreen` consulta la salud real de la API y permite repetir la comprobación tras un fallo. Solo acepta respuestas de entorno `local-sandbox`, `realDispatch=false` y `realPayments=false`. Si la API anuncia `driverSandbox=true`, la pantalla muestra esa capacidad como local; no deduce disponibilidad comercial.

La ubicación se consulta mediante `checkPermission`; la pantalla no llama a `requestPermission` ni obtiene GPS. Explica cómo seguir con selección manual cuando el permiso esté denegado o no pueda consultarse.

Los destinos recientes y favoritos se pueden borrar con confirmación. La eliminación se limita a las dos claves de preferencias del ID de sesión actual. No se borran el perfil, tema, reservas, documentos de prueba ni datos de otra sesión. Las pruebas comprueban este aislamiento.

SMS, Apple, Google y Mapbox Standard quedan explícitamente pendientes de configuración y credenciales. La pantalla no acepta secretos ni simula una conexión con esos proveedores. El mapa web disponible es MapLibre/OpenFreeMap; búsquedas y rutas reales usan Photon/OSRM y requieren internet. La salud de la API no garantiza que esos proveedores públicos estén disponibles.

## Revisión del puente cartográfico

Se inspeccionó el adaptador iframe. Los mensajes entrantes comprueban mismo origen y `event.source == frame.contentWindow`, además del identificador `nova-map`. Los listeners se eliminan en `dispose`. La observación previa de que el mapa se recentraba tras elegir un punto tiene una causa explícita: `BookingScreen.choose` llama a `map.recenter` para enfocar la selección; no demuestra una fuga de mensajes entre mapas.

## Verificación de este bloque

La pantalla de conexiones y su gateway tienen tres pruebas: rechazo de una API con indicadores de producción, borrado aislado por sesión y recuperación de conexión con consulta de permiso sin solicitud. Las tres pasaron. El análisis enfocado se ejecutó y las advertencias de estilo se corrigieron; el resultado final se comunica al integrador.

NOVA Driver y sus endpoints se verifican por los agentes responsables y en la integración principal. Este documento no declara resultados de pruebas del flujo Driver antes de recibir esa evidencia. El backend, API, rutas y pantalla principal se mantienen fuera de los archivos propiedad de este bloque.
