import 'package:accessibility_service/legacy/pages/screen_time_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.gida.app/screen_time');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  List<Map<String, Object>>? apps;
  bool readFails = false;
  int settingsRequests = 0;

  setUp(() {
    apps = null;
    readFails = false;
    settingsRequests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getTodayUsage':
          if (readFails) throw PlatformException(code: 'USAGE_READ_FAILED');
          return apps;
        case 'openUsageAccessSettings':
          settingsRequests++;
          return null;
        default:
          throw MissingPluginException();
      }
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets(
    'shows permission and refreshes usage when returning to the app',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ScreenTimePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kullanım erişimini aç'));
      await tester.pumpAndSettle();
      expect(settingsRequests, 1);

      apps = [
        {'packageName': 'app.notes', 'appName': 'Notlar', 'durationMs': 45000},
        {'packageName': 'app.music', 'appName': 'Müzik', 'durationMs': 3720000},
      ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Kullanım erişimini aç'), findsNothing);
      final notesRow = find.byKey(const ValueKey('app.notes'));
      final musicRow = find.byKey(const ValueKey('app.music'));
      expect(
        find.descendant(of: musicRow, matching: find.text('1 sa 2 dk')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: notesRow, matching: find.text('45 sn')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(musicRow).dy,
        lessThan(tester.getTopLeft(notesRow).dy),
      );

      apps = null;
      await tester.tap(find.byTooltip('Yenile'));
      await tester.pumpAndSettle();
      expect(find.text('Kullanım erişimini aç'), findsOneWidget);
      expect(find.text('Müzik'), findsNothing);
    },
  );

  testWidgets('distinguishes a read error from empty usage', (tester) async {
    readFails = true;
    await tester.pumpWidget(const MaterialApp(home: ScreenTimePage()));
    await tester.pumpAndSettle();
    expect(find.text('Ekran süresi okunamadı.'), findsOneWidget);

    readFails = false;
    apps = [];
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(
      find.text('Bugün için uygulama kullanım kaydı bulunamadı.'),
      findsOneWidget,
    );
  });

  testWidgets('shows the daily total, top five chart and a complete list', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    apps = [
      for (var index = 1; index <= 6; index++)
        {
          'packageName': 'app.$index',
          'appName': 'Uygulama $index',
          'durationMs': index * 60000,
        },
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

    expect(find.text('21 dk'), findsOneWidget);
    expect(find.byTooltip('Uygulama 6 · 6 dk'), findsOneWidget);
    expect(find.byTooltip('Uygulama 1 · 1 dk'), findsNothing);
    expect(tester.takeException(), isNull);

    final lastApp = find.byKey(const ValueKey('app.1'));
    await tester.scrollUntilVisible(lastApp, 200);
    expect(lastApp, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
