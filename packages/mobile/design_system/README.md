# NOVA Design System

Paquete Flutter compartido por Rider y, posteriormente, Driver.

- `NovaTheme.light` / `.dark`: esquema semántico, tipografía, formularios y superficies.
- `NovaTokens`: marca, colores de estado y movimiento.
- `NovaBrand`: símbolo vectorial original dibujado con CustomPainter; etiqueta accesible.
- `NovaButton`: objetivo táctil mínimo de 56 px y bloqueo de doble envío durante carga.
- `NovaTextField`: etiqueta persistente, errores y autocompletado nativo.
- `NovaSurface`, `NovaEmptyState`: presentación y estados vacíos.
- `NovaGallery`: revisión visual con tema y tamaño de texto del dispositivo.

No se limitan las preferencias de escala de texto. Formularios y galería usan desplazamiento vertical. El tema incluye Manrope e Inter localmente, sin peticiones de fuentes en ejecución. Fuentes variables oficiales de https://github.com/google/fonts, carpetas ofl/manrope y ofl/inter, bajo SIL Open Font License 1.1; licencias adjuntas en assets/fonts. Se conserva fallback del sistema para caracteres no cubiertos.

Verificación: `flutter analyze` y `flutter test`. Las pruebas comprueban galería con texto al 200% en ambos temas y bloqueo durante envío. No representan una auditoría completa de accesibilidad ni mediciones de rendimiento.

## Recursos de marca nativos

`tool/generate_brand_assets.py` rasteriza el símbolo vectorial propio con Pillow, sin IA ni descargas. Genera los PNG de iconos iOS/Android y el splash iOS; actualiza `assets/branding/nova-symbol.svg` como referencia vectorial. Ejecutar con Python y Pillow en un entorno virtual local. Los recursos Android vectoriales/adaptativos y los temas de splash están en `apps/rider_mobile/android/app/src/main/res`; el storyboard iOS usa fondo obsidiana y la imagen centrada. Los iconos iOS son RGB opacos y el sistema aplica su máscara.

El símbolo es estático; no hay esperas artificiales ni animaciones nativas que bloqueen el arranque. Las actualizaciones de estado de sesión pertenecen a Rider.
