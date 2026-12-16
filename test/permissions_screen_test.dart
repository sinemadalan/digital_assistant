import 'package:accessibility_service/app/gida_runtime.dart';
import 'package:accessibility_service/app/gida_theme.dart';
import 'package:accessibility_service/l10n/generated/gida_localizations.dart';
import 'package:accessibility_service/screens/permissions_screen.dart';
import 'package:accessibility_service/widgets/gida_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('permission cards preserve their actions and continue state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final runtime = _PermissionsRuntime();
    addTearDown(runtime.dispose);
    var continued = false;

    await tester.pumpWidget(
      _localizedApp(
        child: PermissionsScreen(
          runtime: runtime,
          brightness: Brightness.light,
          onContinue: () => continued = true,
          onSkip: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final logo = tester.widget<GidaLogo>(find.byType(GidaLogo));
    expect(logo.horizontal, isTrue);
    expect(logo.onDarkBackground, isFalse);
    final locked = find.widgetWithText(
      FilledButton,
      '1 required permission left',
    );
    expect(tester.widget<FilledButton>(locked).onPressed, isNull);
    expect(find.text('Required'), findsOneWidget);

    await tester.tap(find.text('Enabled'));
    expect(runtime.usageSettingsOpened, 1);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(runtime.accessibilitySettingsOpened, 1);
    expect(find.text('Required'), findsNothing);

    await tester.tap(find.text('Allow alerts'));
    await tester.pumpAndSettle();
    expect(runtime.notificationRequests, 1);
    expect(find.text('Enabled'), findsNWidgets(3));
    final notificationCard = find.ancestor(
      of: find.text('Notifications'),
      matching: find.byType(GidaSurfaceCard),
    );
    final notificationsEnabled = find.descendant(
      of: notificationCard,
      matching: find.byType(TextButton),
    );
    expect(tester.widget<TextButton>(notificationsEnabled).onPressed, isNull);

    await tester.tap(find.text('Continue'));
    expect(continued, isTrue);
  });

  testWidgets(
    'dark permissions remain usable on a short screen with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final runtime = _PermissionsRuntime();
      addTearDown(runtime.dispose);
      var skipped = false;

      await tester.pumpWidget(
        _localizedApp(
          locale: const Locale('tr'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          child: PermissionsScreen(
            runtime: runtime,
            brightness: Brightness.dark,
            onContinue: () {},
            onSkip: () => skipped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<GidaLogo>(find.byType(GidaLogo)).onDarkBackground,
        isTrue,
      );
      final notifications = find.widgetWithText(
        FilledButton,
        'Bildirimlere izin ver',
      );
      await tester.scrollUntilVisible(notifications, 100);
      await tester.pumpAndSettle();
      await tester.ensureVisible(notifications);
      await tester.pumpAndSettle();
      expect(notifications.hitTestable(), findsOneWidget);
      await tester.tap(notifications);
      await tester.pumpAndSettle();
      expect(runtime.notificationRequests, 1);

      final skip = find.text('Atla');
      await tester.scrollUntilVisible(skip, 100);
      await tester.ensureVisible(skip);
      await tester.pumpAndSettle();
      await tester.tap(skip);
      expect(skipped, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

MaterialApp _localizedApp({
  required Widget child,
  Locale locale = const Locale('en'),
  TransitionBuilder? builder,
}) => MaterialApp(
  theme: GidaTheme.light,
  locale: locale,
  localizationsDelegates: GidaLocalizations.localizationsDelegates,
  supportedLocales: GidaLocalizations.supportedLocales,
  builder: builder,
  home: child,
);

class _PermissionsRuntime extends GidaRuntime {
  @override
  bool accessibilityEnabled = false;

  @override
  bool get usageAccessEnabled => true;

  @override
  bool notificationAllowed = false;

  int accessibilitySettingsOpened = 0;
  int usageSettingsOpened = 0;
  int notificationRequests = 0;

  @override
  Future<void> openAccessibilitySettings() async {
    accessibilitySettingsOpened++;
    accessibilityEnabled = true;
    notifyListeners();
  }

  @override
  Future<void> openUsageAccessSettings() async => usageSettingsOpened++;

  @override
  Future<void> requestNotificationPermission() async {
    notificationRequests++;
    notificationAllowed = true;
    notifyListeners();
  }
}
