import 'package:accessibility_service/app/gida_runtime.dart';
import 'package:accessibility_service/app/gida_theme.dart';
import 'package:accessibility_service/l10n/generated/gida_localizations.dart';
import 'package:accessibility_service/screens/gida_shell.dart';
import 'package:accessibility_service/screens/permissions_screen.dart';
import 'package:accessibility_service/screens/usage_screen.dart';
import 'package:accessibility_service/widgets/gida_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('usage opens as a separate route and back returns to Home', (
    tester,
  ) async {
    final runtime = _PairedRuntime();
    addTearDown(runtime.dispose);
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();
    expect(
      tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
      isFalse,
    );
    expect(find.text('Protection is active'), findsOneWidget);
    expect(find.text('5h 4m today'), findsOneWidget);
    expect(find.text('Usage'), findsNothing);

    final activity = find.text('App usage & limits');
    await tester.tap(activity);
    await tester.pumpAndSettle();
    expect(find.byType(UsageScreen), findsOneWidget);
    expect(find.byType(GidaBottomNavigationBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(UsageScreen), findsNothing);
    expect(activity, findsOneWidget);

    await tester.tap(activity);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(activity, findsOneWidget);
  });

  testWidgets('permissions are still reachable from the separate usage route', (
    tester,
  ) async {
    final runtime = _PairedRuntime()..usageAccessEnabled = false;
    addTearDown(runtime.dispose);

    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();
    await tester.tap(find.text('App usage & limits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to permissions'));
    await tester.pumpAndSettle();
    expect(find.byType(PermissionsScreen), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(UsageScreen), findsNothing);
    expect(find.text('App usage & limits'), findsOneWidget);
  });

  testWidgets('dark Home fits a narrow screen with large text and scrolls', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    final runtime = _PairedRuntime();
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      _app(
        runtime,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
      isTrue,
    );

    final supportDescription = find.text(
      'Private 24/7 text support • Crisis Text Line',
    );
    await tester.scrollUntilVisible(supportDescription, 100);
    await tester.pumpAndSettle();
    expect(supportDescription, findsOneWidget);
    expect(find.textContaining('Free,'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

MaterialApp _app(GidaRuntime runtime, {TransitionBuilder? builder}) =>
    MaterialApp(
      theme: GidaTheme.light,
      locale: const Locale('en'),
      localizationsDelegates: GidaLocalizations.localizationsDelegates,
      supportedLocales: GidaLocalizations.supportedLocales,
      builder: builder,
      home: GidaShell(
        runtime: runtime,
        onBrightnessChanged: (_) {},
        onLocaleChanged: (_) {},
      ),
    );

class _PairedRuntime extends GidaRuntime {
  @override
  bool get isInitialized => true;

  @override
  bool get isPaired => true;

  @override
  bool get accessibilityEnabled => true;

  @override
  bool usageAccessEnabled = true;

  @override
  bool get hasRequiredPermissions => usageAccessEnabled;

  @override
  Duration get todayTotal => const Duration(hours: 5, minutes: 4);
}
