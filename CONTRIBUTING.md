# Contribuir

Leer `AGENTS.md`, `ARCHITECTURE.md` y `SECURITY.md`. Trabajar exclusivamente en fases 0/1 hasta aprobación. Evitar módulos vacíos, APIs inventadas, secretos y datos ficticios presentados como reales.

1. Inspeccionar cambios locales antes de editar; no sobrescribir trabajo ajeno.
2. Mantener widgets pequeños y lógica de dominio fuera de pantallas.
3. Usar contratos y adaptadores para proveedores externos.
4. Ejecutar formato, análisis y pruebas desde `apps/rider_mobile`.
5. Documentar comandos, resultado real, limitaciones y plataformas no verificadas.

```sh
dart format lib test
flutter analyze
flutter test
flutter build web --debug --dart-define=APP_ENV=development --dart-define=DEMO_MODE=true
```

Usar la misma versión Flutter del CI mientras se valida una actualización. Conservar `pubspec.lock` de la aplicación y revisar cambios de dependencias. No ejecutar instalaciones globales, `sudo`, pagos, publicación o infraestructura comercial sin autorización aplicable.

Las revisiones de UI deben incluir claro/oscuro, escalado de texto, teclado, Safe Areas, lector de pantalla, permiso denegado y estado sin conexión. No afirmar rendimiento sin mediciones en hardware.
