import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'driver_api.dart';

class DriverField {
  const DriverField(
    this.name,
    this.label,
    this.value, {
    this.number = false,
    this.money = false,
    this.options,
  });
  final String name, label, value;
  final bool number, money;
  final Map<String, String>? options;
}

Future<DriverJson?> showDriverForm(
  BuildContext context, {
  required String title,
  required List<DriverField> fields,
}) => showDialog<DriverJson>(
  context: context,
  builder: (_) => _DriverForm(title: title, fields: fields),
);

class _DriverForm extends StatefulWidget {
  const _DriverForm({required this.title, required this.fields});
  final String title;
  final List<DriverField> fields;
  @override
  State<_DriverForm> createState() => _DriverFormState();
}

class _DriverFormState extends State<_DriverForm> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final f in widget.fields) f.name: TextEditingController(text: f.value),
  };
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void save() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(context, {
      for (final f in widget.fields)
        f.name: f.number
            ? (f.money
                  ? (double.parse(controllers[f.name]!.text) * 100).round()
                  : num.parse(controllers[f.name]!.text))
            : controllers[f.name]!.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Laboratorio local. Usa información ficticia; no se verifica una identidad ni un vehículo real.',
              ),
              const SizedBox(height: 20),
              for (final f in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: f.options != null
                      ? DropdownButtonFormField<String>(
                          initialValue: controllers[f.name]!.text,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: f.label),
                          items: f.options!.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              controllers[f.name]!.text = v ?? f.value,
                        )
                      : TextFormField(
                          key: ValueKey('driver-field-${f.name}'),
                          controller: controllers[f.name],
                          decoration: InputDecoration(labelText: f.label),
                          keyboardType: f.number
                              ? const TextInputType.numberWithOptions(
                                  decimal: true,
                                )
                              : TextInputType.text,
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Completa este campo.';
                            }
                            if (f.number) {
                              final n = num.tryParse(v);
                              if (n == null || !n.isFinite || n < 0) {
                                return 'Introduce un número válido.';
                              }
                            }
                            return null;
                          },
                        ),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      NovaButton(onPressed: save, child: const Text('Guardar')),
    ],
  );
}
