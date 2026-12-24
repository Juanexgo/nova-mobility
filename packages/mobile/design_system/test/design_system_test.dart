import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';

void main() {
  testWidgets('Gallery remains usable at large text scale in both themes', (
    tester,
  ) async {
    for (final theme in [NovaTheme.light, NovaTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: const NovaGallery(),
        ),
      );
      expect(find.text('Sistema NOVA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
  test('semantic theme colors meet WCAG AA text contrast (4.5:1)', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
    }

    for (final theme in [NovaTheme.light, NovaTheme.dark]) {
      final s = theme.colorScheme;
      final panel = theme.brightness == Brightness.dark
          ? NovaTokens.graphite
          : Colors.white;
      expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(s.primary, s.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(s.error, s.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(s.onSurface, panel), greaterThanOrEqualTo(4.5));
      expect(contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
      final success = theme.brightness == Brightness.dark
          ? NovaTokens.successOnDark
          : NovaTokens.success;
      expect(contrast(success, panel), greaterThanOrEqualTo(4.5));
    }
    expect(contrast(Colors.white, NovaTokens.blue), greaterThanOrEqualTo(4.5));
  });

  testWidgets('Loading prevents duplicate submissions', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: NovaTheme.light,
        home: Scaffold(
          body: NovaButton(
            onPressed: () {
              calls++;
            },
            loading: true,
            child: const Text('Continuar'),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(FilledButton));
    expect(calls, 0);
  });
}
