import 'package:accessibility_service/pages/screen_time_page.dart';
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
      expect(find.text('1 sa 2 dk'), findsOneWidget);
      expect(find.text('45 sn'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Müzik')).dy,
        lessThan(tester.getTopLeft(find.text('Notlar')).dy),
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
}
