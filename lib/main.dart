import 'package:flutter/material.dart';
import 'Util/user_auth_manager.dart' as auth;
import 'main_apps.dart' as apps;
import 'main_browser.dart' as browser;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final isAuthenticated = await auth.synchronizeAuthStateOnStartup();
  runApp(RootApp(isAuthenticated: isAuthenticated));
}

class RootApp extends StatelessWidget {
  final bool isAuthenticated;

  const RootApp({super.key, required this.isAuthenticated});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: ServiceSwitcher(isAuthenticated: isAuthenticated),
    );
  }
}

class ServiceSwitcher extends StatelessWidget {
  final bool isAuthenticated;

  const ServiceSwitcher({super.key, required this.isAuthenticated});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => apps.MyApp(isAuthenticated),
                ),
              ),
              child: const Text('Apps'),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const browser.MyApp(),
                ),
              ),
              child: const Text('Browser'),
            ),
          ],
        ),
      ),
    );
  }
}