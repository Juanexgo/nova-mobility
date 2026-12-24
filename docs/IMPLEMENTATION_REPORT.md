> Informe histórico del primer bloque (15 diciembre). Para el alcance vigente de fases1/2 en localhost, consultar docs/PHASES_1_2_LOCALHOST.md y docs/LOCALHOST_TEST_REPORT.md.

# NOVA Mobility · informe de implementación
Fecha de trabajo: 15 diciembre 2026, America/Merida.
Proyecto: `/Users/juancanul/Developer/nova-mobility`.

## Resultado del bloque
Base de fases 0/1 implementada en archivos reales, con build web debug ejecutable. La fase 1 permanece abierta: falta validación móvil con token y proveedores reales, además de revisión de aceptación. Fase 2 no iniciada.

## Implementado
- Git inicializado, estructura mínima sin módulos vacíos, configuración de entorno, wrapper del SDK y script de preview local.
- NOVA Rider Flutter con Riverpod, GoRouter y localización es-MX.
- Sistema de diseño compartido con temas claro/oscuro/sistema, tokens, símbolo propio, botones, campos, superficies, estados vacíos y galería. Se crean componentes conforme se usan, no todos los de la visión final.
- Manrope e Inter locales con OFL. Imagen original de bienvenida generada, identidad y recursos nativos/web centralizados.
- App icons iOS/Android/web; adaptive y monochrome Android; splash iOS y Android/Android12+ configurados.
- Welcome conectada a teléfono → OTP → registro → explicación de ubicación → Home.
- Demo explícita con código público 246810, caducidad, reenvío con contador, límites locales de intentos, errores, consentimiento de desarrollo, sesión segura local, restauración, cierre y expiración activa/al reanudar.
- Demo bloqueada por release, APP_ENV=production o DEMO_MODE=false. No emite JWT ni SMS falsos. Producción falla cerrada sin proveedor.
- Permiso de ubicación mientras se usa; denegación permite introducir coordenadas manuales; sin ubicación de fondo.
- Paquete MapEngine con adaptador oficial Mapbox Standard iOS/Android, cámara inicial en centro Mérida, cambio 2D/3D, recentrado y luz día/noche según tema. Sin token, ilustración geométrica explícita sin datos de calles/conductores. Este adaptador compila estáticamente; su ejecución real no se verificó.
- Home con controles, panel expandible/colapsable por gesto y navegación flotante ocultable al explorar/expandir y con teclado. Cuenta y cierre funcionales; Actividad/Pagos son estados vacíos explícitos. Búsqueda/reservas identificadas como fase 2, sin simular una reserva.
- Contrato OpenAPI propuesto, arquitectura, seguridad, modelo de amenazas inicial, plan de pruebas, rendimiento y CI preparado.

## Archivos
Todo el proyecto es nuevo; no se sobrescribió código previo del usuario. Flutter generó scaffolding iOS/Android/web y se adaptaron sus recursos y configuraciones. El inventario completo está en `docs/FILE_MANIFEST.txt`.
Principales: `apps/rider_mobile/lib/main.dart`, `features/auth/auth_controller.dart`, `features/home/home_screen.dart`, `packages/mobile/design_system/lib/nova_design_system.dart`, `packages/mobile/map_engine/lib/nova_map_engine.dart`; cuatro archivos de pruebas Rider y prueba del paquete visual; pubspec/locks; recursos y fuentes; CI y documentación raíz. Las instrucciones originales se conservan en docs/PROJECT_BRIEF.md.

## Decisiones
Monorepo reducido a aplicación + dos paquetes compartidos. Backend futuro monolito NestJS, sin construir funciones de fases posteriores. Firebase es candidato de autenticación evaluado, sin contratar/configurar. Demo separada y explícita permite revisar primera experiencia sin credenciales. No se incluyeron dependencias/paquetes vacíos de Drift, ledger, pagos o dispatch. pnpm workspaces preparado para proyectos TS futuros; Pub Workspaces se pospone mientras los paquetes se vinculan por path.

## Verificaciones y comandos reales
- Inspección pwd/rg/ls, espacio df, Git init, versiones y flutter doctor -v.
- Flutter create --platforms=ios,android,web; pub get; dart format.
- Flutter analyze Rider: sin incidencias tras corregir integración.
- Flutter test Rider: 13 aprobadas y 1 omitida explícitamente por ser guard para production.
- Guard separado: flutter test --dart-define=APP_ENV=production --dart-define=DEMO_MODE=true test/config_guard_test.dart: 1 aprobada.
- Paquete design_system: analyze limpio, 2 pruebas aprobadas.
- Paquete map_engine: pub get/analyze limpio.
- Flutter build web --debug --no-wasm-dry-run con development/demo: build generado. Servido en 127.0.0.1:8787 y abierto en navegador integrado; bienvenida y teléfono/OTP revisados a tamaño móvil. Home revisada tras recarga: sesión restaurada correctamente en navegador real. Ajustado padding de superficies/barra para recuperar espacio cartográfico.
- ibtool compiló LaunchScreen.storyboard con salida 0; XML Android y dimensiones de iconos inspeccionados. Esto no equivale a compilar toda la app móvil.
- Flutter build ios --simulator --debug --no-codesign: comenzó resolución SwiftPM de Mapbox; detenido por falta de margen en disco. Se retiraron únicamente build/ios generado. No se usó el iPhone personal.
- Flutter build apk --debug --no-pub: falla por Java Runtime ausente; Android cmdline-tools también ausente según doctor.
- git ls-remote confirmó que hash del SDK local coincide con tag Flutter 3.44.6. CI preparado con ese tag; no ejecutado en GitHub.
- Git diff --check: incidencias de espacios en OFL descargadas corregidas sin cambiar su contenido legal.

## Fallos encontrados y corregidos
Conflicto Size Flutter/Mapbox → import limitado. API cameraOptions deprecada → viewport. Overflow del botón a texto 200% → Flexible. ListTile tras superficie opaca → Material local. Acción de activar ubicación → petición real al llegar a Home. Controllers manuales → liberación tras cierre. Sesión activa vencida → temporizador y validación al reanudar. Primera carga web blanca → CanvasKit incluido y bootstrap local con errores visibles. Deployment iOS13 incompatible Mapbox → iOS14. Firma Android release con debug removida; team personal iOS no incorporado.

## Límites y credenciales
- Mapbox necesita token público autorizado, cuotas y validación nativa/cobertura de edificios en Mérida. No se declara 3D real verificado ni navegación giro a giro.
- Teléfono soporta inicialmente México +52; selector internacional pendiente. Apple/Google, SMS real, backend, JWT/refresh rotation/revocación servidor pendientes de proveedor y credenciales. Los controles OTP actuales son locales y no seguridad de servidor.
- Perfil demo persiste mediante FlutterSecureStorage en la app. Tests usan SessionStore en memoria; persistencia web observada al recargar y abrir Home directamente. Falta verificar keychain/keystore con relanzamiento móvil.
- Aviso de desarrollo disponible; términos/privacidad comerciales requieren redacción/revisión antes de usuarios reales.
- No hay offline de mapas, búsqueda/geocoding, vehículos reales, reservas, pagos, driver/admin/business ni navegación nativa avanzada.
- Sin benchmark FPS, batería, accesibilidad con lector real, goldens aprobados, E2E móvil o build firmado. No se declara producción ni cumplimiento regulatorio.
- Herramientas nativas/espacio deben resolverse antes de volver a intentar builds grandes; no se instalaron herramientas globales ni se eliminaron datos ajenos.

## Siguiente bloque autorizado
Completar herramientas locales cuando el propietario disponga espacio, ejecutar simulador iOS/dispositivo de pruebas Android, incorporar Mapbox y auth con configuración segura, comprobar persistencia nativa y permisos, revisar todos los criterios de ROADMAP. Mantener fase 2 bloqueada hasta revisión/aprobación de fase 1.
