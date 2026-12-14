import 'dart:async';

import 'package:flutter/material.dart';

import 'gida_runtime.dart';
import 'gida_theme.dart';
import '../screens/gida_shell.dart';

class GidaApp extends StatefulWidget {
  const GidaApp({super.key});

  @override
  State<GidaApp> createState() => _GidaAppState();
}

class _GidaAppState extends State<GidaApp> {
  late final GidaRuntime _runtime;

  @override
  void initState() {
    super.initState();
    _runtime = GidaRuntime();
    unawaited(_runtime.initialize());
  }

  @override
  void dispose() {
    _runtime.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'GiDA',
    debugShowCheckedModeBanner: false,
    theme: GidaTheme.light,
    home: GidaShell(runtime: _runtime),
  );
}
