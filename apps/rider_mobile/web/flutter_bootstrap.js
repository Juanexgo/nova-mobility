{{flutter_js}}
{{flutter_build_config}}
const config = {canvasKitBaseUrl: 'canvaskit/'};
_flutter.loader.load({
  config,
  onEntrypointLoaded: async (engineInitializer) => {
    try {
      const app = await engineInitializer.initializeEngine(config);
      await app.runApp();
    } catch (error) {
      document.body.textContent = 'No se pudo iniciar NOVA. Recarga la página para volver a intentarlo.';
      console.error('NOVA initialization failed', error);
    }
  }
}).catch((error) => {
  document.body.textContent = 'No se pudieron cargar los recursos de NOVA. Revisa tu conexión y recarga.';
  console.error('NOVA resources failed', error);
});
