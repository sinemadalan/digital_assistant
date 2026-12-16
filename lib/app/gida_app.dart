import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../l10n/generated/gida_localizations.dart';
import 'gida_runtime.dart';
import 'gida_theme.dart';
import '../screens/gida_shell.dart';

class GidaApp extends StatefulWidget {
  const GidaApp({super.key});

  @override
  State<GidaApp> createState() => _GidaAppState();
}

class _GidaAppState extends State<GidaApp> {
  static const _storage = FlutterSecureStorage();
  static const _localeKey = 'gida_ui_locale';

  late final GidaRuntime _runtime;
  Locale? _locale;
  Future<void> _localeWrite = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _runtime = GidaRuntime();
    unawaited(_runtime.initialize());
    unawaited(_restoreLocale());
  }

  Future<void> _restoreLocale() async {
    try {
      final language = await _storage.read(key: _localeKey);
      if (!mounted || _locale != null) return;
      for (final locale in GidaLocalizations.supportedLocales) {
        if (locale.languageCode == language) {
          setState(() => _locale = locale);
          return;
        }
      }
    } catch (_) {
      // The device locale is used if the preference cannot be read.
    }
  }

  void _selectLocale(Locale locale) {
    setState(() => _locale = locale);
    _localeWrite = _localeWrite.then((_) async {
      try {
        await _storage.write(key: _localeKey, value: locale.languageCode);
      } catch (_) {
        // The locale stays active for this session if storage is unavailable.
      }
    });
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
    locale: _locale,
    localizationsDelegates: GidaLocalizations.localizationsDelegates,
    supportedLocales: GidaLocalizations.supportedLocales,
    home: GidaShell(runtime: _runtime, onLocaleChanged: _selectLocale),
  );
}
