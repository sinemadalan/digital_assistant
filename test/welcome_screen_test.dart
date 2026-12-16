import 'package:accessibility_service/app/gida_app.dart';
import 'package:accessibility_service/app/gida_runtime.dart';
import 'package:accessibility_service/app/gida_theme.dart';
import 'package:accessibility_service/l10n/generated/gida_localizations.dart';
import 'package:accessibility_service/screens/gida_shell.dart';
import 'package:accessibility_service/screens/pairing_screen.dart';
import 'package:accessibility_service/screens/welcome_screen.dart';
import 'package:accessibility_service/widgets/gida_onboarding_background.dart';
import 'package:accessibility_service/widgets/gida_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pairing keeps the welcome theme and can return to welcome', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    final runtime = _ReadyRuntime();
    addTearDown(runtime.dispose);

    Brightness? brightness;
    await tester.pumpWidget(
      _localizedApp(
        home: StatefulBuilder(
          builder: (context, setState) => GidaShell(
            runtime: runtime,
            brightness: brightness,
            onBrightnessChanged: (value) => setState(() => brightness = value),
            onLocaleChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final light = find.widgetWithIcon(IconButton, Icons.light_mode_rounded);
    final dark = find.widgetWithIcon(IconButton, Icons.dark_mode_rounded);
    final logo = find.byType(GidaLogo);
    expect(tester.widget<IconButton>(dark).isSelected, isTrue);
    expect(tester.widget<GidaLogo>(logo).onDarkBackground, isTrue);

    await tester.tap(light);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(light).isSelected, isTrue);
    expect(tester.widget<GidaLogo>(logo).onDarkBackground, isFalse);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(PairingScreen), findsOneWidget);
    expect(tester.widget<GidaLogo>(logo).onDarkBackground, isFalse);
    expect(tester.widget<GidaLogo>(logo).horizontal, isTrue);

    final backLabel = MaterialLocalizations.of(
      tester.element(find.byType(PairingScreen)),
    ).backButtonTooltip;
    await tester.tap(find.byTooltip(backLabel));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(light).isSelected, isTrue);

    await tester.tap(dark);
    await tester.pumpAndSettle();
    expect(tester.widget<GidaLogo>(logo).onDarkBackground, isTrue);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(PairingScreen), findsOneWidget);
    expect(find.text('Connect your phone'), findsOneWidget);
    expect(tester.widget<GidaLogo>(logo).onDarkBackground, isTrue);
    final connect = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(connect.style?.backgroundColor?.resolve({}), gidaOnboardingTeal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome branding is centered above the start button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const safeTop = 32.0;

    await tester.pumpWidget(
      _localizedApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(padding: const EdgeInsets.only(top: safeTop, bottom: 20)),
          child: child!,
        ),
        home: WelcomeScreen(
          brightness: Brightness.light,
          onBrightnessChanged: (_) {},
          onGetStarted: () {},
          onLocaleChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final logoTop = tester.getTopLeft(find.byType(GidaLogo)).dy;
    final subtitleBottom = tester
        .getBottomRight(find.text('Your space for healthy digital balance.'))
        .dy;
    final buttonTop = tester.getTopLeft(find.byType(FilledButton)).dy;
    expect(
      (logoTop + subtitleBottom) / 2,
      closeTo((safeTop + buttonTop) / 2, 1),
    );
  });

  testWidgets('welcome action is reachable on a short screen with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var started = false;

    await tester.pumpWidget(
      _localizedApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: WelcomeScreen(
          brightness: Brightness.light,
          onBrightnessChanged: (_) {},
          onGetStarted: () => started = true,
          onLocaleChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final action = find.text('Get started');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);

    expect(started, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pairing centers the form and leaves both fields empty', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final runtime = _ReadyRuntime();
    addTearDown(runtime.dispose);

    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        _localizedApp(
          home: PairingScreen(
            runtime: runtime,
            brightness: brightness,
            onPairingComplete: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Phone name'), findsOneWidget);
      expect(find.textContaining("Don't have a code yet"), findsNothing);
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      for (final field in tester.widgetList<TextField>(fields)) {
        expect(field.decoration?.hintText, isNull);
        expect(field.controller?.text, isEmpty);
      }

      final headingTop = tester.getTopLeft(find.text('Connect your phone')).dy;
      final lastElement = brightness == Brightness.dark
          ? find.byType(GidaSurfaceCard)
          : find.byType(FilledButton);
      final contentBottom = tester.getBottomRight(lastElement).dy;
      final viewport = tester.getRect(find.byType(SingleChildScrollView));
      expect((headingTop + contentBottom) / 2, closeTo(viewport.center.dy, 1));
    }
  });

  testWidgets('pairing form is reachable on a short screen with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final runtime = _ReadyRuntime();
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      _localizedApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: PairingScreen(
          runtime: runtime,
          brightness: Brightness.dark,
          onPairingComplete: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final connect = find.text('Connect device');
    await tester.ensureVisible(connect);
    await tester.pumpAndSettle();
    await tester.tap(connect);
    await tester.pumpAndSettle();

    expect(find.text('Please enter a 6-digit pairing code.'), findsOneWidget);
    expect(
      find.text('Please enter a name for this phone before continuing.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'chosen language continues through the existing onboarding flow',
    (tester) async {
      final runtime = _ReadyRuntime();
      addTearDown(runtime.dispose);
      var locale = const Locale('en');
      Brightness? brightness;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _localizedApp(
            locale: locale,
            home: GidaShell(
              runtime: runtime,
              brightness: brightness,
              onBrightnessChanged: (value) =>
                  setState(() => brightness = value),
              onLocaleChanged: (value) => setState(() => locale = value),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('TR'));
      await tester.pumpAndSettle();
      expect(find.text('GiDA’ya hoş geldin'), findsOneWidget);
      expect(find.byTooltip('Koyu tema'), findsOneWidget);

      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome to GiDA'), findsOneWidget);
      await tester.tap(find.text('TR'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Koyu tema'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Başla'));
      await tester.pumpAndSettle();

      expect(find.text('Telefonunu bağla'), findsOneWidget);
      expect(find.text('TR'), findsNothing);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '123456');
      await tester.enterText(fields.at(1), 'Telefon');
      final connect = find.text('Cihazı bağla');
      await tester.ensureVisible(connect);
      await tester.pumpAndSettle();
      await tester.tap(connect);
      await tester.pumpAndSettle();

      expect(find.text('İzinler'), findsOneWidget);
      expect(
        tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
        isTrue,
      );
      await tester.tap(find.text('Atla'));
      await tester.pumpAndSettle();
      expect(find.text('Etkinlik'), findsOneWidget);
      expect(
        tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
        isTrue,
      );
      expect(find.text('Kullanım'), findsNothing);

      await tester.tap(find.text('Ayarlar'));
      await tester.pumpAndSettle();
      expect(find.text('Ayarlar'), findsNWidgets(2));
      await tester.tap(find.text('Ana ekran'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Uygulama kullanımı ve sınırlar'));
      await tester.pumpAndSettle();
      expect(find.text('Uygulama kullanımı'), findsOneWidget);
      expect(find.byType(GidaBottomNavigationBar), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byIcon(Icons.account_circle), findsNothing);
      expect(find.text('EN'), findsNothing);
    },
  );

  testWidgets(
    'the app restores explicitly chosen language and theme after restart',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = const [Locale('en')];
      dispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(dispatcher.clearLocalesTestValue);
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      final messenger = tester.binding.defaultBinaryMessenger;
      for (final channel in [
        MethodChannel('com.your.package/accessibility_commands'),
        MethodChannel('com.your.package/auth_status'),
        MethodChannel('com.gida.app/accessibility_events'),
        MethodChannel('com.gida.app/accessibility_control'),
        MethodChannel('com.gida.app/screen_time'),
        MethodChannel('com.gida.app/usage_limits'),
      ]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'isReauthenticationRequired') return false;
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      }

      await tester.pumpWidget(const GidaApp());
      await tester.pumpAndSettle();
      expect(find.text('Welcome to GiDA'), findsOneWidget);
      await tester.tap(find.text('TR'));
      await tester.pumpAndSettle();
      expect(find.text('GiDA’ya hoş geldin'), findsOneWidget);
      await tester.tap(find.byTooltip('Koyu tema'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const GidaApp());
      await tester.pumpAndSettle();
      expect(find.text('GiDA’ya hoş geldin'), findsOneWidget);
      expect(
        tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
        isTrue,
      );
    },
  );
}

MaterialApp _localizedApp({
  required Widget home,
  Locale locale = const Locale('en'),
  TransitionBuilder? builder,
}) => MaterialApp(
  theme: GidaTheme.light,
  locale: locale,
  localizationsDelegates: GidaLocalizations.localizationsDelegates,
  supportedLocales: GidaLocalizations.supportedLocales,
  builder: builder,
  home: home,
);

class _ReadyRuntime extends GidaRuntime {
  @override
  bool get isInitialized => true;

  @override
  bool isPaired = false;

  @override
  Future<PairingAttempt> pair({
    required String code,
    required String deviceName,
  }) async {
    isPaired = true;
    notifyListeners();
    return const PairingAttempt(success: true);
  }
}
