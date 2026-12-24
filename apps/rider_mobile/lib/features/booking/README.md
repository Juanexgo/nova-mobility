# Primera reserva local

`BookingScreen` conecta búsqueda, puntos de origen/destino, hasta tres paradas, programación, ruta, categorías, cotización y confirmación. `BookingActivity` recupera/cancela reservas persistidas por la API localhost. El contrato HTTP está encapsulado en `BookingGateway`/`BookingApi`; los importadores pueden utilizar `booking.dart`.

## Datos reales y de prueba
- Modo inicial: búsqueda Photon/OpenStreetMap y rutas OSRM a través de la API local. Las consultas y coordenadas se transmiten a esos proveedores; el mapa real puede solicitar recursos a sus proveedores cartográficos.
- Interruptor explícito de recorrido reproducible: puntos sintéticos y ruta sintética, marcados DEMO. Un favorito demo no puede usarse silenciosamente en modo de datos reales.
- Todos los precios, métodos de pago y reservas permanecen en sandbox local. NOVA Go/Comfort/XL son categorías de prueba; Black/Electric/Pet aparecen no habilitadas. No se afirma disponibilidad de conductores, tráfico en tiempo real ni ETA de recogida. No hay cargos, tarjetas reales, dispatch ni viajes activos.
- Métodos de prueba: efectivo o tarjeta de prueba sin solicitar datos bancarios. Las notas de entrada/preferencias no deben incluir datos sensibles.

## Estado y recuperación
Las cotizaciones provienen del servidor y vencen en 120 segundos según su timestamp; el cliente nunca determina el monto. La confirmación usa una clave de idempotencia estable. Ante una respuesta incierta se conserva una copia inmutable del primer payload, se bloquean cambios y se reintenta exactamente la misma solicitud. Actividad permite comprobar el registro. Los rechazos definitivos de validación liberan el intento para corrección; los cambios de ruta/categoría generan nuevas cotizaciones solamente fuera de una confirmación pendiente.

Favoritos Casa/Trabajo y ocho recientes se guardan localmente con SharedPreferences y se separan por identificador de sesión local. No son una bóveda de datos ni se sincronizan con cuentas reales. Los resultados del autocompletado ignoran respuestas obsoletas; no cambian silenciosamente al catálogo demo si falla la red.

## Verificación ejecutada
`dart analyze lib/features/booking test/booking_test.dart`: limpio.
`flutter test test/booking_test.dart`: nueve pruebas aprobadas: búsqueda obsoleta, paradas/precio/expiración servidor, doble confirmación/reintentos inmutables, cambio de modo, programación inválida, persistencia de favoritos/recientes separada por sesión, puntos demo bloqueados en modo real, interfaz a 360 px con texto 200%, y flujo completo hasta confirmación local.

La ejecución real en navegador y el arranque de ambos servidores se validan por integración principal. Pruebas con gateway falso no sustituyen esa verificación.
