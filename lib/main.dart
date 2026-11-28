import 'package:flutter/material.dart';
import 'Util/user_auth_manager.dart' as auth;
import 'main_browser.dart' as browser;
import 'pages/control_panel.dart';
import 'pages/login_page.dart';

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
      theme: ThemeData(primarySwatch: Colors.blue),
      home: MainTabsScreen(isAuthenticated: isAuthenticated),
    );
  }
}

class MainTabsScreen extends StatefulWidget {
  final bool isAuthenticated;

  const MainTabsScreen({super.key, required this.isAuthenticated});

  @override
  State<MainTabsScreen> createState() => _MainTabsScreenState();
}

class _MainTabsScreenState extends State<MainTabsScreen> {
  late int _selectedIndex;
  late final List<Widget> _pages;

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.isAuthenticated ? 0 : 2;

    _pages = [
      ControlPanel(onSelectTab: _selectTab),
      const browser.MyApp(),
      LoginPage(onSelectTab: _selectTab), // <-- Pass _selectTab here
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab, // Reuse the same helper here
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Control Panel',
          ),
          NavigationDestination(
            icon: Icon(Icons.public_outlined),
            selectedIcon: Icon(Icons.public),
            label: 'Browser',
          ),
          NavigationDestination(
            icon: Icon(Icons.login_outlined),
            selectedIcon: Icon(Icons.login),
            label: 'Login',
          ),
        ],
      ),
    );
  }
}