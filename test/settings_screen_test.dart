import 'package:accessibility_service/app/gida_runtime.dart';
import 'package:accessibility_service/app/gida_theme.dart';
import 'package:accessibility_service/l10n/generated/gida_localizations.dart';
import 'package:accessibility_service/screens/gida_shell.dart';
import 'package:accessibility_service/screens/settings_screen.dart';
import 'package:accessibility_service/screens/welcome_screen.dart';
import 'package:accessibility_service/widgets/gida_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Settings displays the device and examples and updates preferences',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final runtime = _PairedRuntime();
      addTearDown(runtime.dispose);
      await tester.pumpWidget(_SettingsApp(runtime: runtime));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.account_circle), findsNothing);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Paired phone'), findsOneWidget);
      expect(find.text('Example parent'), findsOneWidget);
      expect(find.text('Parent link pending'), findsOneWidget);
      expect(find.text('Example'), findsOneWidget);
      expect(find.text('Example teacher 1, Example teacher 2'), findsOneWidget);

      await tester.tap(find.text('Linked Teachers'));
      await tester.pumpAndSettle();
      expect(find.text('Example teacher 2'), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
        isTrue,
      );
      await tester.tap(find.text('TR'));
      await tester.pumpAndSettle();
      expect(find.text('Ayarlar'), findsNWidgets(2));
      expect(find.text('Örnek ebeveyn'), findsOneWidget);

      await tester.tap(find.text('Ana ekran'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
        isTrue,
      );
      expect(find.byType(SettingsScreen), findsNothing);
    },
  );

  testWidgets('revoke still requires confirmation and returns to welcome', (
    tester,
  ) async {
    final runtime = _PairedRuntime();
    addTearDown(runtime.dispose);
    await tester.pumpWidget(_SettingsApp(runtime: runtime));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    final revoke = find.text('Revoke access');
    await tester.scrollUntilVisible(revoke, 100);
    await tester.pumpAndSettle();
    await tester.tap(revoke);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(runtime.revokeCalls, 0);
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(revoke);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: revoke),
    );
    await tester.pumpAndSettle();
    expect(runtime.revokeCalls, 1);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('settings remain scrollable on a short screen with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final runtime = _PairedRuntime();
    addTearDown(runtime.dispose);
    await tester.pumpWidget(
      _SettingsApp(
        runtime: runtime,
        textScale: 2,
        initialBrightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final revoke = find.widgetWithText(FilledButton, 'Revoke access');
    await tester.scrollUntilVisible(revoke, 100);
    await tester.pumpAndSettle();
    expect(revoke.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _SettingsApp extends StatefulWidget {
  const _SettingsApp({
    required this.runtime,
    this.textScale = 1,
    this.initialBrightness = Brightness.light,
  });

  final GidaRuntime runtime;
  final double textScale;
  final Brightness initialBrightness;

  @override
  State<_SettingsApp> createState() => _SettingsAppState();
}

class _SettingsAppState extends State<_SettingsApp> {
  late Brightness _brightness = widget.initialBrightness;
  Locale _locale = const Locale('en');

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: GidaTheme.light,
    locale: _locale,
    localizationsDelegates: GidaLocalizations.localizationsDelegates,
    supportedLocales: GidaLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(widget.textScale)),
      child: child!,
    ),
    home: GidaShell(
      runtime: widget.runtime,
      brightness: _brightness,
      onBrightnessChanged: (value) => setState(() => _brightness = value),
      onLocaleChanged: (value) => setState(() => _locale = value),
    ),
  );
}

class _PairedRuntime extends GidaRuntime {
  @override
  bool get isInitialized => true;

  @override
  bool isPaired = true;

  @override
  String get deviceName => 'Paired phone';

  int revokeCalls = 0;

  @override
  Future<void> revokeAccess() async {
    revokeCalls++;
    isPaired = false;
    notifyListeners();
  }
}
