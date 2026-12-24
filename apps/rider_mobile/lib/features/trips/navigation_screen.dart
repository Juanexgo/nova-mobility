import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_map_engine/nova_map_engine.dart';
import 'package:nova_navigation_engine/nova_navigation_engine.dart';

/// Replays a trip's route geometry with the deterministic navigation core.
/// It is explicitly a simulation: no GPS, no Mapbox Navigation SDK and no voice.
class NavigationScreen extends StatefulWidget {
  const NavigationScreen({
    super.key,
    required this.originLabel,
    required this.destinationLabel,
    required this.routeCoordinates,
    this.speedMetersPerSecond = 11,
    this.tick = const Duration(milliseconds: 400),
  });
  final String originLabel, destinationLabel;
  /// [longitude, latitude] pairs, as returned by the local route API.
  final List<List<double>> routeCoordinates;
  final double speedMetersPerSecond;
  final Duration tick;
  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  final map = NovaMapController();
  late NavigatorRoute _route = NavigatorRoute(
    widget.routeCoordinates.map((p) => GeoPoint(p[1], p[0])).toList(),
    label: '${widget.originLabel} → ${widget.destinationLabel}',
  );
  late NavigationEngine _engine = NavigationEngine(_route);
  late NavigationState _state = _engine.update(_route.points.first);
  Timer? _timer;
  double _simulatedMeters = 0;
  bool _playing = true, _deviated = false;
  String? _mapError;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.tick, (_) => _advance());
  }

  @override
  void dispose() {
    _timer?.cancel();
    map.dispose();
    super.dispose();
  }

  void _advance() {
    if (!mounted || _state.arrived) return;
    final seconds = widget.tick.inMilliseconds / 1000;
    if (_playing) _simulatedMeters += widget.speedMetersPerSecond * seconds;
    final truth = _route.positionAt(_simulatedMeters);
    final raw = _deviated
        ? GeoPoint(truth.latitude + 0.001, truth.longitude + 0.001)
        : truth;
    final next = _engine.update(
      raw,
      speedMetersPerSecond: _playing ? widget.speedMetersPerSecond : 0,
      headingDegrees: _route.bearingAt(_simulatedMeters),
    );
    if (!next.offRoute && _simulatedMeters - (_lastCentered ?? -1000) > 80) {
      _lastCentered = _simulatedMeters;
      unawaited(map.recenter(next.position.latitude, next.position.longitude));
    }
    setState(() => _state = next);
    if (next.arrived) _timer?.cancel();
  }

  double? _lastCentered;

  void _recalculate() {
    _route = _route.remainingFrom(_state.distanceAlongMeters);
    _engine = NavigationEngine(_route);
    _simulatedMeters = 0;
    _deviated = false;
    _state = _engine.update(_route.points.first, headingDegrees: _route.bearingAt(0));
    setState(() {});
  }

  String _minutes(double seconds) => seconds >= 60
      ? '${(seconds / 60).ceil()} min'
      : '${seconds.round()} s';

  @override
  Widget build(BuildContext context) {
    final instruction = _state.instruction;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: NovaSurface(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Text(
                      maneuverSymbol(instruction.type),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            instruction.text,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            _state.offRoute
                                ? 'Fuera de ruta · recalcula o vuelve al trayecto'
                                : _state.arrived
                                ? 'Destino alcanzado'
                                : 'Hacia ${widget.destinationLabel}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: NovaMap(
                        controller: map,
                        onExplore: () {},
                        onFailure: (message) {
                          if (mounted) setState(() => _mapError = message);
                        },
                      ),
                    ),
                    if (_mapError != null)
                      Positioned(
                        left: 12,
                        top: 12,
                        right: 12,
                        child: NovaSurface(
                          padding: const EdgeInsets.all(10),
                          child: Text(_mapError!, style: const TextStyle(fontSize: 11)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: NovaSurface(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(
                      value: _state.progress,
                      semanticsLabel: 'Progreso del viaje',
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: Text('Quedan ${(_state.remainingMeters / 1000).toStringAsFixed(1)} km')),
                        Text('${_minutes(_state.remainingSeconds)} · ${(_state.remainingMeters).round()} m'),
                      ],
                    ),
                    Text(
                      'Velocidad simulada ${(widget.speedMetersPerSecond * 3.6).round()} km/h · sin cobro',
                      style: const TextStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _state.arrived
                              ? null
                              : () => setState(() => _playing = !_playing),
                          icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                          label: Text(_playing ? 'Pausar' : 'Reanudar'),
                        ),
                        OutlinedButton(
                          onPressed: _deviated ? null : () => setState(() => _deviated = true),
                          child: const Text('Simular desvío'),
                        ),
                        OutlinedButton(
                          onPressed: _state.offRoute ? _recalculate : null,
                          child: const Text('Recalcular ruta'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Simulación local sobre la geometría de la ruta: sin GPS real, sin voz y sin Mapbox Navigation SDK. La cámara y el progreso los calcula el motor de navegación de NOVA.',
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
