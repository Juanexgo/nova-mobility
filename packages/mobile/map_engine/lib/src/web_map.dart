import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

Widget buildWebMap({
  required Listenable controller,
  required Map<String, Object?> Function() configuration,
  required VoidCallback onExplore,
  required ValueChanged<String> onFailure,
  ValueChanged<List<double>>? onPick,
}) => _WebMap(
  controller: controller,
  configuration: configuration,
  onExplore: onExplore,
  onFailure: onFailure,
  onPick: onPick,
);

class _WebMap extends StatefulWidget {
  const _WebMap({
    required this.controller,
    required this.configuration,
    required this.onExplore,
    required this.onFailure,
    this.onPick,
  });
  final Listenable controller;
  final Map<String, Object?> Function() configuration;
  final VoidCallback onExplore;
  final ValueChanged<String> onFailure;
  final ValueChanged<List<double>>? onPick;
  @override
  State<_WebMap> createState() => _WebMapState();
}

class _WebMapState extends State<_WebMap> {
  static int serial = 0;
  late final String view = 'nova-geographic-map-${serial++}';
  late final web.HTMLIFrameElement frame;
  late final JSFunction listener;
  bool ready = false;
  @override
  void initState() {
    super.initState();
    frame = web.HTMLIFrameElement()
      ..src = 'maps/nova-map.html#id=$view'
      ..title = 'Mapa geográfico de NOVA'
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%';
    listener = ((web.MessageEvent event) {
      if (event.origin != web.window.location.origin ||
          event.source != frame.contentWindow ||
          event.data == null) {
        return;
      }
      try {
        final value =
            jsonDecode((event.data as JSString).toDart) as Map<String, dynamic>;
        if (value['source'] != 'nova-map' || value['mapId'] != view) {
          return;
        }
        switch (value['type']) {
          case 'ready':
            ready = true;
            send();
          case 'explore':
            widget.onExplore();
          case 'pick':
            widget.onPick?.call([
              (value['latitude'] as num).toDouble(),
              (value['longitude'] as num).toDouble(),
            ]);
          case 'error':
            widget.onFailure(
              'El mapa no pudo cargar algunos recursos. Revisa la conexión y reintenta.',
            );
        }
      } catch (_) {
        /* Ignore unrecognized messages; never execute received content. */
      }
    }).toJS;
    web.window.addEventListener('message', listener);
    ui_web.platformViewRegistry.registerViewFactory(view, (_) => frame);
    widget.controller.addListener(send);
  }

  void send() {
    if (!ready) {
      return;
    }
    final configuration = widget.configuration();
    frame.title = configuration['provider'] == 'mapbox'
        ? 'Mapa geográfico de NOVA con Mapbox Standard'
        : 'Mapa geográfico de NOVA; OpenStreetMap y OpenFreeMap';
    frame.contentWindow?.postMessage(
      jsonEncode({
        'source': 'nova-app',
        'type': 'state',
        'mapId': view,
        ...configuration,
      }).toJS,
      web.window.location.origin.toJS,
    );
  }

  @override
  void didUpdateWidget(covariant _WebMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(send);
      widget.controller.addListener(send);
    }
    scheduleMicrotask(send);
  }

  @override
  void dispose() {
    widget.controller.removeListener(send);
    web.window.removeEventListener('message', listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: view);
}
