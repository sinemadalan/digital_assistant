import 'package:flutter/material.dart';
import 'pages/control_panel.dart';
import 'pages/login_page.dart';

class MyApp extends StatelessWidget {
  final bool isAuthenticated;

  const MyApp(this.isAuthenticated, {super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(primarySwatch: Colors.blue),
      child: isAuthenticated ? const ControlPanel() : const LoginPage(),
    );
  }
}