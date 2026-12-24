# Entorno observado · 15 diciembre 2026

macOS 26.3 Apple Silicon. Workspace inicial vacío; proyecto creado en `/Users/juancanul/Developer/nova-mobility`, Git inicializado sin remoto ni publicación.

| Herramienta | Resultado real |
| --- | --- |
| Flutter/Dart | No en PATH. SDK local existente `/Users/juancanul/.local/share/fieldpulse/flutter`; 3.44.6 / Dart 3.12.2 |
| Integridad de versión | Canal local user-branch, upstream desconocido; hash ee80f08bbf coincide con tag oficial 3.44.6 verificado con git ls-remote. No se cambió SDK ni configuración global. |
| flutter doctor -v | Ejecutado; incidencias de PATH/canal, Android cmdline-tools y CocoaPods |
| Xcode | 26.6 (17F113); runtime iOS 26.5 instalado, ningún simulador creado/arrancado |
| iOS | Se intentó build simulator debug sin firma. SwiftPM comenzó descarga de Mapbox; detenido preventivamente cuando el disco quedó con unos 500 MB. No se afirma fallo de código ni build exitoso. Artefactos build/ios generados retirados. Deployment target ajustado a iOS14 por Mapbox. |
| CocoaPods | No en PATH. Flutter intentó SwiftPM; ausencia de Pods no fue el bloqueo observado de esa ejecución. |
| Android SDK | Presente en ~/Library/Android/sdk, platform android-37.0; cmdline-tools ausente |
| Android Studio/JDK | Android Studio no encontrado en /Applications; java_home no localiza runtime. Build APK intentado y falla: Unable to locate a Java Runtime. |
| Node/pnpm | 24.13.1 / 12.6.0 |
| Docker | 29.4.3 instalado; daemon no responde, no se inició ni creó infraestructura |
| Git | 2.50.1 Apple Git-155 |
| Almacenamiento | ~3.9 GB iniciales; mínimo observado ~325 MB durante builds. Recuperó ~1.9 GB al terminar compiladores y retirar build iOS; puede variar por swap del sistema. |
| Web | Compilación debug completada y abierta en navegador integrado. CanvasKit local para evitar depender de CDN de engine. |

No se usó sudo ni se instalaron herramientas globales. Se reutilizaron SDK y registros oficiales de dependencias; fuentes locales OFL y artefactos nativos intentados por SwiftPM. No se tocó el iPhone personal detectado por flutter doctor.

Para validación móvil pendiente: liberar espacio con decisión del propietario; completar JDK17+ y cmdline-tools/SDK compatibles y licencias; verificar SwiftPM y dependencias iOS; crear simulador o usar dispositivo de pruebas. No ejecutar descargas grandes con el disco en este estado.
