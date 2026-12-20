import 'package:accessibility_service/app/gida_runtime.dart';
import 'package:accessibility_service/app/gida_theme.dart';
import 'package:accessibility_service/legacy/services/screen_time_service.dart';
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
    expect(find.text('5h 4m'), findsWidgets);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Usage'), findsNothing);

    final activity = find.text('Screen time');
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

  testWidgets('Home shows the three most used apps in descending order', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final runtime = _PairedRuntime()
      ..todayUsage = const [
        AppScreenTime(
          packageName: 'example.fourth',
          appName: 'Fourth app',
          duration: Duration(seconds: 12),
        ),
        AppScreenTime(
          packageName: 'example.second',
          appName: 'Second app',
          duration: Duration(minutes: 3, seconds: 25),
        ),
        AppScreenTime(
          packageName: 'example.first',
          appName: 'First app',
          duration: Duration(minutes: 4, seconds: 52),
        ),
        AppScreenTime(
          packageName: 'example.third',
          appName: 'Third app',
          duration: Duration(minutes: 2, seconds: 11),
        ),
      ];
    addTearDown(runtime.dispose);

    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();

    final first = find.text('First app');
    final second = find.text('Second app');
    final third = find.text('Third app');
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
    expect(tester.getTopLeft(second).dy, lessThan(tester.getTopLeft(third).dy));
    expect(find.text('Fourth app'), findsNothing);
    expect(find.text('10m 40s'), findsOneWidget);
    expect(find.text('4m 52s'), findsOneWidget);
    expect(find.text('3m 25s'), findsOneWidget);
    expect(find.text('2m 11s'), findsOneWidget);
  });

  testWidgets('usage shows seconds for short sessions in the chart and list', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final runtime = _PairedRuntime()
      ..todayUsage = const [
        AppScreenTime(
          packageName: 'example.limited',
          appName: 'Limited',
          duration: Duration(minutes: 1, seconds: 15),
        ),
        AppScreenTime(
          packageName: 'com.google.android.googlequicksearchbox',
          appName: 'Google',
          duration: Duration(seconds: 30),
        ),
        AppScreenTime(
          packageName: 'example.brief',
          appName: 'Brief',
          duration: Duration(milliseconds: 250),
        ),
        AppScreenTime(
          packageName: 'example.idle',
          appName: 'Idle',
          duration: Duration.zero,
        ),
      ]
      ..dailyLimits = const [
        AppUsageLimit(
          packageName: 'example.limited',
          appName: 'Limited',
          dailyLimit: Duration(minutes: 2),
        ),
      ];
    addTearDown(runtime.dispose);

    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Screen time'));
    await tester.pumpAndSettle();

    expect(find.text('1m 45s'), findsOneWidget);
    expect(find.text('1m 15s'), findsOneWidget);
    expect(find.text('30s'), findsOneWidget);
    expect(find.text('30s used'), findsOneWidget);
    expect(find.text('45s left'), findsOneWidget);
    expect(find.text('<1s used'), findsOneWidget);
    expect(find.text('0s used'), findsOneWidget);
  });

  testWidgets('Home measures progress only against apps with daily limits', (
    tester,
  ) async {
    final runtime = _PairedRuntime()
      ..todayUsage = const [
        AppScreenTime(
          packageName: 'example.limited',
          appName: 'Limited',
          duration: Duration(minutes: 35),
        ),
        AppScreenTime(
          packageName: 'example.unlimited',
          appName: 'Unlimited',
          duration: Duration(minutes: 90),
        ),
      ]
      ..dailyLimits = const [
        AppUsageLimit(
          packageName: 'example.limited',
          appName: 'Limited',
          dailyLimit: Duration(hours: 1),
        ),
      ];
    addTearDown(runtime.dispose);

    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();

    expect(find.text('2h 5m'), findsOneWidget);
    expect(find.text('35m of 1h 0m daily limit'), findsOneWidget);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, closeTo(35 / 60, 0.001));
  });

  testWidgets('Home opens notification permissions and the resource list', (
    tester,
  ) async {
    final runtime = _PairedRuntime();
    addTearDown(runtime.dispose);
    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notification settings'));
    await tester.pumpAndSettle();
    expect(find.byType(PermissionsScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    final viewAll = find.text('View all');
    await tester.ensureVisible(viewAll);
    await tester.pumpAndSettle();
    await tester.tap(viewAll);
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('COMMON SENSE')),
      findsOneWidget,
    );
  });

  testWidgets('permissions are still reachable from the separate usage route', (
    tester,
  ) async {
    final runtime = _PairedRuntime()..usageAccessEnabled = false;
    addTearDown(runtime.dispose);

    await tester.pumpWidget(_app(runtime));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.gpp_bad), findsOneWidget);
    expect(find.text('Permissions needed'), findsOneWidget);
    expect(find.text('Allow access to stay safe.'), findsOneWidget);
    final permissionsLink = tester.widget<Text>(find.text('Go to permissions'));
    expect(permissionsLink.style?.decoration, TextDecoration.underline);
    await tester.tap(find.text('Screen time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to permissions'));
    await tester.pumpAndSettle();
    expect(find.byType(PermissionsScreen), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(UsageScreen), findsNothing);
    expect(find.text('Screen time'), findsOneWidget);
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
  List<AppScreenTime>? todayUsage = const [
    AppScreenTime(
      packageName: 'example.default',
      appName: 'Example',
      duration: Duration(hours: 5, minutes: 4),
    ),
  ];

  @override
  List<AppUsageLimit>? dailyLimits;

  @override
  Duration get todayTotal => (todayUsage ?? const <AppScreenTime>[]).fold(
    Duration.zero,
    (sum, app) => sum + app.duration,
  );
}
