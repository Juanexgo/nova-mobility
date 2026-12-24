import 'src/web_map_stub.dart'
    if (dart.library.js_interop) 'src/web_map.dart'
    as web_map;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

@immutable
class GeoCoordinate {
  const GeoCoordinate(this.latitude, this.longitude);
  final double latitude, longitude;
}

abstract interface class MapEngine {
  Future<void> setPerspective(bool threeDimensional);
  Future<void> recenter(double latitude, double longitude);
  Future<void> setRoute(List<GeoCoordinate> coordinates);
  Future<void> clearRoute();
}

class NovaMapController extends ChangeNotifier implements MapEngine {
  double latitude = 20.9674, longitude = -89.6237;
  bool selectedCenter = false;
  List<GeoCoordinate> route = const [];
  @override
  Future<void> setRoute(List<GeoCoordinate> value) async {
    route = List.unmodifiable(value);
    notifyListeners();
  }

  @override
  Future<void> clearRoute() => setRoute(const []);
  MapboxMap? map;
  bool threeDimensional = true;
  @override
  Future<void> setPerspective(bool value) async {
    threeDimensional = value;
    notifyListeners();
    await map?.easeTo(
      CameraOptions(pitch: value ? 55 : 0),
      MapAnimationOptions(duration: 650),
    );
  }

  @override
  Future<void> recenter(double latitude, double longitude) async {
    selectedCenter = true;
    this.latitude = latitude;
    this.longitude = longitude;
    notifyListeners();
    await map?.easeTo(
      CameraOptions(
        center: Point(coordinates: Position(longitude, latitude)),
        zoom: 15,
        pitch: threeDimensional ? 55 : 0,
      ),
      MapAnimationOptions(duration: 800),
    );
  }
}

class NovaMap extends StatelessWidget {
  const NovaMap({
    super.key,
    required this.controller,
    required this.onExplore,
    required this.onFailure,
    this.onPick,
  });
  final NovaMapController controller;
  final VoidCallback onExplore;
  final ValueChanged<String> onFailure;
  final ValueChanged<GeoCoordinate>? onPick;
  static const token = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');
  static bool get available =>
      kIsWeb ||
      (token.isNotEmpty &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.android));
  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return web_map.buildWebMap(
        controller: controller,
        configuration: () => {
          'center': [controller.longitude, controller.latitude],
          'mapboxToken': token,
          'provider': token.isEmpty ? 'openfreemap' : 'mapbox',
          'selectedCenter': controller.selectedCenter,
          'route': controller.route
              .map((p) => [p.longitude, p.latitude])
              .toList(),
          'threeDimensional': controller.threeDimensional,
          'dark': Theme.of(context).brightness == Brightness.dark,
          'reducedMotion': MediaQuery.disableAnimationsOf(context),
        },
        onExplore: onExplore,
        onFailure: onFailure,
        onPick: (value) => onPick?.call(GeoCoordinate(value[0], value[1])),
      );
    }
    if (!available) {
      const environment = String.fromEnvironment(
        'APP_ENV',
        defaultValue: 'development',
      );
      const demo = bool.fromEnvironment('DEMO_MODE', defaultValue: true);
      if (kReleaseMode || environment == 'production' || !demo) {
        return const Center(
          child: Text('Mapa no configurado para esta plataforma.'),
        );
      }
      return GestureDetector(
        onPanUpdate: (_) => onExplore(),
        child: Semantics(
          label: 'Ilustración de desarrollo; no es un mapa geográfico',
          child: CustomPaint(
            painter: CityPainter(
              Theme.of(context).brightness == Brightness.dark,
              controller.threeDimensional,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
    }
    return MapWidget(
      key: ValueKey('mapbox-standard-${Theme.of(context).brightness.name}'),
      styleUri: MapboxStyles.STANDARD,
      viewport: CameraViewportState(
        center: Point(coordinates: Position(-89.6237, 20.9674)),
        zoom: 15,
        pitch: 55,
      ),
      onMapCreated: (map) => controller.map = map,
      onScrollListener: (_) => onExplore(),
      onMapLoadErrorListener: (_) => onFailure(
        'No se pudo cargar el mapa. Revisa conexión y token de Mapbox.',
      ),
      onStyleLoadedListener: (_) async {
        try {
          await controller.map?.style.setStyleImportConfigProperty(
            'basemap',
            'lightPreset',
            Theme.of(context).brightness == Brightness.dark ? 'night' : 'day',
          );
        } catch (_) {
          onFailure('No fue posible aplicar la iluminación del mapa.');
        }
      },
    );
  }
}

/// Decorative city geometry, deliberately unrelated to actual streets or vehicles.
class CityPainter extends CustomPainter {
  CityPainter(this.dark, this.threeD);
  final bool dark, threeD;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = dark ? const Color(0xff11161b) : const Color(0xffe9e9e2),
    );
    canvas.save();
    canvas.translate(size.width / 2, size.height * .42);
    canvas.rotate(-.32);
    if (threeD) {
      canvas.scale(1.05, .68);
    }
    final paint = Paint();
    for (var x = -8; x < 8; x++) {
      for (var y = -10; y < 10; y++) {
        final rect = Rect.fromLTWH(x * 68, y * 90, 52, 73);
        if ((x * 7 + y) % 9 == 0) {
          paint.color = dark
              ? const Color(0xff233b32)
              : const Color(0xffc3d0ba);
        } else {
          paint.color = dark
              ? const Color(0xff252b30)
              : const Color(0xffd4d6cf);
        }
        if (threeD) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rect.shift(const Offset(7, 9)),
              const Radius.circular(4),
            ),
            Paint()..color = Colors.black.withValues(alpha: .12),
          );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          paint,
        );
        if (threeD) {
          canvas.drawRect(
            Rect.fromLTWH(rect.left + 7, rect.top + 8, 35, 52),
            Paint()
              ..color = dark
                  ? const Color(0xff32393e)
                  : const Color(0xffe1e2dc),
          );
        }
      }
    }
    paint
      ..color = const Color(0xff2563eb)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(-200, 190)
      ..lineTo(-8, 190)
      ..lineTo(-8, -175)
      ..lineTo(210, -175);
    canvas.drawPath(path, paint);
    canvas.drawCircle(
      const Offset(-8, 10),
      18,
      Paint()..color = const Color(0xff2563eb).withValues(alpha: .16),
    );
    canvas.drawCircle(
      const Offset(-8, 10),
      6,
      Paint()..color = const Color(0xff2563eb),
    );
    canvas.restore();
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: dark ? .4 : .03),
            Colors.transparent,
            (dark ? const Color(0xff09090b) : Colors.white).withValues(
              alpha: .8,
            ),
          ],
          stops: const [0, .45, 1],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(CityPainter oldDelegate) =>
      dark != oldDelegate.dark || threeD != oldDelegate.threeD;
}
