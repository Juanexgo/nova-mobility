library;

import 'package:flutter/material.dart';

abstract final class NovaTokens {
  static const obsidian = Color(0xFF09090B);
  static const graphite = Color(0xFF27272A);
  static const silver = Color(0xFFA1A1AA);
  static const pearl = Color(0xFFF5F5F4);
  static const blue = Color(0xFF2563EB);
  static const blueDark = Color(0xFF60A5FA);
  static const success = Color(0xFF15803D);
  static const successOnDark = Color(0xFF4ADE80);
  static const warning = Color(0xFF92400E);
  static const error = Color(0xFFB91C1C);
  static const radius = 24.0;
  static const motion = Duration(milliseconds: 240);
  static const curve = Curves.easeOutCubic;
}

abstract final class NovaTheme {
  static ThemeData get light => _theme(Brightness.light);
  static ThemeData get dark => _theme(Brightness.dark);
  static ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: NovaTokens.blue,
          brightness: brightness,
        ).copyWith(
          primary: dark ? NovaTokens.blueDark : NovaTokens.blue,
          onPrimary: dark ? NovaTokens.obsidian : Colors.white,
          surface: dark ? NovaTokens.obsidian : NovaTokens.pearl,
          onSurface: dark ? NovaTokens.pearl : NovaTokens.obsidian,
          error: dark ? const Color(0xFFFCA5A5) : NovaTokens.error,
        );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      fontFamily: 'packages/nova_design_system/Manrope',
      fontFamilyFallback: const ['packages/nova_design_system/Inter', '.SF Pro Text', 'Roboto'],
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 64,
          height: 1.04,
          fontWeight: FontWeight.w700,
          letterSpacing: -3,
        ),
        displayMedium: TextStyle(
          fontSize: 48,
          height: 1.08,
          fontWeight: FontWeight.w600,
          letterSpacing: -2,
        ),
        headlineLarge: TextStyle(
          fontSize: 34,
          height: 1.15,
          fontWeight: FontWeight.w600,
          letterSpacing: -1,
        ),
        headlineMedium: TextStyle(
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.7,
        ),
        titleLarge: TextStyle(
          fontSize: 22,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          height: 1.4,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.5),
        bodyMedium: TextStyle(fontSize: 14, height: 1.5),
        labelLarge: TextStyle(
          fontSize: 15,
          height: 1.4,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          height: 1.4,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
        ),
      ).apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.onSurface.withValues(alpha: 0.12),
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? NovaTokens.graphite : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 19,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.onSurface.withValues(alpha: 0.14),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NovaTokens.blue, width: 2),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
    );
  }
}

/// Original vector mark formed by connected directional strokes.
class NovaBrand extends StatelessWidget {
  const NovaBrand({
    super.key,
    this.size = 48,
    this.color,
    this.wordmark = false,
  });
  final double size;
  final Color? color;
  final bool wordmark;
  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: 'NOVA Mobility',
      image: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _NovaMarkPainter(ink),
            ),
            if (wordmark) ...[
              const SizedBox(width: 12),
              Text(
                'NOVA',
                style: TextStyle(
                  color: ink,
                  fontSize: size * 0.55,
                  fontWeight: FontWeight.w700,
                  letterSpacing: size * 0.06,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NovaMarkPainter extends CustomPainter {
  const _NovaMarkPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.115
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.square;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.18, size.height * 0.79)
        ..lineTo(size.width * 0.18, size.height * 0.22)
        ..lineTo(size.width * 0.80, size.height * 0.79)
        ..lineTo(size.width * 0.80, size.height * 0.22),
      paint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.80, size.height * 0.08),
      size.width * 0.055,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_NovaMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class NovaButton extends StatelessWidget {
  const NovaButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.secondary = false,
    this.loading = false,
  });
  final VoidCallback? onPressed;
  final Widget child;
  final bool secondary;
  final bool loading;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = secondary ? scheme.onSurface : Colors.white;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: secondary
              ? scheme.onSurface.withValues(alpha: 0.07)
              : NovaTokens.blue,
          foregroundColor: foreground,
          minimumSize: const Size(48, 56),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: Theme.of(context).textTheme.labelLarge,
        ),
        child: loading
            ? Semantics(
                label: 'Cargando',
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: foreground,
                  ),
                ),
              )
            : child,
      ),
    );
  }
}

class NovaTextField extends StatelessWidget {
  const NovaTextField({
    super.key,
    required this.controller,
    required this.label,
    this.keyboardType,
    this.onChanged,
    this.errorText,
    this.autofillHints,
    this.maxLength,
    this.textInputAction,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final Iterable<String>? autofillHints;
  final int? maxLength;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: keyboardType,
    onChanged: onChanged,
    autofillHints: autofillHints,
    maxLength: maxLength,
    textInputAction: textInputAction,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      labelText: label,
      errorText: errorText,
      counterText: '',
    ),
  );
}

class NovaSurface extends StatelessWidget {
  const NovaSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.radius = NovaTokens.radius,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? NovaTokens.graphite
          : Colors.white,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      ),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class NovaEmptyState extends StatelessWidget {
  const NovaEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.explore_outlined,
  });
  final String title;
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ),
  );
}

class NovaGallery extends StatefulWidget {
  const NovaGallery({super.key});
  @override
  State<NovaGallery> createState() => _NovaGalleryState();
}

class _NovaGalleryState extends State<NovaGallery> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sistema NOVA')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const NovaBrand(size: 56, wordmark: true),
          const SizedBox(height: 32),
          Text(
            'Tu ciudad.\nTu movimiento.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children:
                [
                      NovaTokens.obsidian,
                      NovaTokens.blue,
                      NovaTokens.success,
                      NovaTokens.warning,
                      NovaTokens.error,
                    ]
                    .map(
                      (color) => Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    )
                    .toList(),
          ),
          const SizedBox(height: 24),
          NovaTextField(controller: _controller, label: 'Nombre'),
          const SizedBox(height: 16),
          NovaButton(onPressed: () {}, child: const Text('Comenzar')),
          const SizedBox(height: 12),
          NovaButton(
            onPressed: () {},
            secondary: true,
            child: const Text('Ahora no'),
          ),
          const SizedBox(height: 12),
          const NovaButton(onPressed: null, child: Text('No disponible')),
          const SizedBox(height: 24),
          const NovaSurface(
            child: NovaEmptyState(
              title: 'Tu próximo movimiento',
              message: 'Tus viajes aparecerán aquí cuando estén disponibles.',
            ),
          ),
        ],
      ),
    ),
  );
}
