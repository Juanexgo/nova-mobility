import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import '../auth/auth_controller.dart';

/// Account actions for the local sandbox; no external identity is implied.
class AccountPanel extends StatelessWidget {
  const AccountPanel({
    super.key,
    required this.auth,
    required this.onTheme,
    required this.onLoggedOut,
    this.extras = const [],
  });
  final AuthController auth;
  final List<Widget> extras;
  final VoidCallback onTheme, onLoggedOut;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auth,
    builder: (context, _) {
      final session = auth.session;
      if (session == null) {
        return const NovaEmptyState(
          title: 'Sesión finalizada',
          message: 'Vuelve a iniciar sesión para continuar.',
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TU CUENTA',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(session.name, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(session.phone),
          const SizedBox(height: 20),
          const Text(
            'Entorno local de pruebas. Tu perfil no acredita una identidad real y las reservas no solicitan conductores ni realizan cobros.',
          ),
          const SizedBox(height: 20),
          ...extras,
          NovaButton(
            onPressed: auth.busy
                ? null
                : () => showDialog<void>(
                    context: context,
                    builder: (_) => _ProfileDialog(auth: auth),
                  ),
            child: const Text('Editar perfil'),
          ),
          const SizedBox(height: 12),
          NovaButton(
            onPressed: onTheme,
            secondary: true,
            child: const Text('Cambiar tema'),
          ),
          const SizedBox(height: 12),
          NovaButton(
            onPressed: auth.busy
                ? null
                : () async {
                    await auth.logout();
                    if (auth.session == null) onLoggedOut();
                  },
            secondary: true,
            child: const Text('Cerrar sesión'),
          ),
          const SizedBox(height: 16),
          if (auth.error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                auth.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const Text(
            'Cerrar sesión elimina el perfil de este dispositivo. Las reservas sandbox se conservan en la base local del servidor, vinculadas al identificador de la sesión anterior.',
          ),
        ],
      );
    },
  );
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.auth});
  final AuthController auth;
  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final first = TextEditingController(
    text: widget.auth.session?.firstName,
  );
  late final last = TextEditingController(text: widget.auth.session?.lastName);
  @override
  void dispose() {
    first.dispose();
    last.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.auth,
    builder: (context, _) => AlertDialog(
      title: const Text('Editar perfil demo'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: first,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: last,
                maxLength: 120,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Apellidos'),
              ),
              if (widget.auth.error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    widget.auth.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: widget.auth.busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: widget.auth.busy
              ? null
              : () async {
                  final saved = await widget.auth.updateProfile(
                    firstName: first.text,
                    lastName: last.text,
                  );
                  if (saved && context.mounted) Navigator.pop(context);
                },
          child: Text(widget.auth.busy ? 'Guardando…' : 'Guardar cambios'),
        ),
      ],
    ),
  );
}
