import 'package:accessibility_service/legacy/pages/screen_time_page.dart';
import 'package:accessibility_service/legacy/pages/usage_limits_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const usageChannel = MethodChannel('com.gida.app/screen_time');
  const limitsChannel = EventChannel('com.gida.app/usage_limits');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  List<Map<String, Object>>? usage;
  List<Map<String, Object>>? limits;
  late MockStreamHandlerEventSink limitEvents;
  var settingsOpened = 0;
  var refreshRequests = 0;
  var fullUsageReads = 0;
  var durationReads = 0;

  setUp(() {
    usage = null;
    limits = null;
    settingsOpened = 0;
    refreshRequests = 0;
    fullUsageReads = 0;
    durationReads = 0;
    messenger.setMockMethodCallHandler(usageChannel, (call) async {
      switch (call.method) {
        case 'getTodayUsage':
          fullUsageReads++;
          return usage;
        case 'getTodayUsageDurations':
          durationReads++;
          final apps = usage;
          return apps == null
              ? null
              : {
                  for (final app in apps)
                    app['packageName'] as String: app['durationMs'] as int,
                };
        case 'openUsageAccessSettings':
          settingsOpened++;
          return null;
        case 'refreshUsageLimits':
          refreshRequests++;
          return null;
        default:
          throw MissingPluginException();
      }
    });
  });

  void installLimitsStream() {
    messenger.setMockStreamHandler(
      limitsChannel,
      MockStreamHandler.inline(
        onListen: (_, events) {
          limitEvents = events;
          events.success(limits);
        },
      ),
    );
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(usageChannel, null);
    messenger.setMockStreamHandler(limitsChannel, null);
  });

  testWidgets('opens from screen time and updates limit status live', (
    tester,
  ) async {
    installLimitsStream();
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    usage = [_usage('instagram', 'Instagram', 35)];
    limits = [
      _limit('instagram', 'Instagram', 30),
      _limit('photos', 'Fotoğraflar', 20),
    ];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: const ScreenTimePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kullanım Limitleri'));
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
    expect(fullUsageReads, 1);
    expect(durationReads, 1);

    final instagram = find.byKey(const ValueKey('instagram'));
    await tester.scrollUntilVisible(instagram, 100);
    expect(
      find.descendant(
        of: instagram,
        matching: find.text('Günlük limit · 30 dk'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: instagram,
        matching: find.text('Günlük limitinizi aştınız'),
      ),
      findsOneWidget,
    );
    final photos = find.byKey(const ValueKey('photos'));
    await tester.scrollUntilVisible(photos, 100);
    expect(
      find.descendant(of: photos, matching: find.text('0 dk kullanıldı')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    limitEvents.success([_limit('instagram', 'Instagram', 35)]);
    await tester.pumpAndSettle();
    expect(find.text('Günlük limitiniz doldu'), findsOneWidget);
    expect(find.text('Günlük limitinizi aştınız'), findsNothing);

    usage = [_usage('instagram', 'Instagram', 36)];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('36 dk kullanıldı'), findsOneWidget);
    expect(durationReads, 2);
    expect(fullUsageReads, 1);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(fullUsageReads, 2);
    expect(durationReads, 2);
    final usageRow = find.byKey(const ValueKey('instagram'));
    await tester.scrollUntilVisible(usageRow, 100);
    expect(
      find.descendant(of: usageRow, matching: find.text('36 dk')),
      findsOneWidget,
    );
  });

  testWidgets(
    'distinguishes unavailable limits, empty limits and missing usage access',
    (tester) async {
      installLimitsStream();
      await tester.pumpWidget(const MaterialApp(home: UsageLimitsPage()));
      await tester.pumpAndSettle();
      expect(find.text('Limit bilgisi alınamadı'), findsOneWidget);
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(refreshRequests, 1);

      limitEvents.success([]);
      await tester.pumpAndSettle();
      expect(find.text('Etkin kullanım limiti yok'), findsOneWidget);

      limitEvents.success([_limit('instagram', 'Instagram', 30)]);
      await tester.pumpAndSettle();
      expect(find.text('Günlük limit · 30 dk'), findsOneWidget);
      expect(find.text('0 dk kullanıldı'), findsNothing);
      await tester.tap(find.text('Kullanım erişimini aç'));
      await tester.pumpAndSettle();
      expect(settingsOpened, 1);

      usage = [_usage('instagram', 'Instagram', 12)];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('12 dk kullanıldı'), findsOneWidget);
      expect(find.text('18 dk kaldı'), findsOneWidget);
    },
  );
}

Map<String, Object> _usage(String package, String name, int minutes) => {
  'packageName': package,
  'appName': name,
  'durationMs': minutes * 60000,
};

Map<String, Object> _limit(String package, String name, int minutes) => {
  'packageName': package,
  'appName': name,
  'dailyLimitMs': minutes * 60000,
};
