import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/screen_time_service.dart';
import '../ui/screen_time_usage.dart';
import 'usage_limits_page.dart';

class ScreenTimePage extends StatefulWidget {
  const ScreenTimePage({super.key});

  @override
  State<ScreenTimePage> createState() => _ScreenTimePageState();
}

class _ScreenTimePageState extends State<ScreenTimePage>
    with WidgetsBindingObserver {
  final _service = const ScreenTimeService();
  late Future<List<AppScreenTime>?> _usage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _usage = _service.getTodayUsage();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _refresh();
    }
  }

  void _refresh() {
    final usage = _service.getTodayUsage();
    setState(() {
      _usage = usage;
    });
  }

  Future<void> _openUsageLimits() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const UsageLimitsPage()));
    if (mounted) _refresh();
  }

  Future<void> _openSettings() async {
    try {
      await _service.openUsageAccessSettings();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kullanım erişimi ayarları açılamadı.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: const Color(0xFF17243A),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        title: const Text('Ekran Süresi'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: _openUsageLimits,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE8EEFF),
                      foregroundColor: const Color(0xFF263F8E),
                    ),
                    icon: const Icon(Icons.timelapse_rounded),
                    label: const Text('Kullanım Limitleri'),
                  ),
                ),
              ),
            ),
            Expanded(child: _buildUsage()),
          ],
        ),
      ),
    );
  }

  Widget _buildUsage() => FutureBuilder<List<AppScreenTime>?>(
    future: _usage,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return _message('Ekran süresi okunamadı.', 'Tekrar dene', _refresh);
      }

      final apps = snapshot.data;
      if (apps == null) {
        return _message(
          'Uygulama sürelerini görmek için Android ayarlarında GiDA’ya kullanım erişimi ver.',
          'Kullanım erişimini aç',
          _openSettings,
        );
      }
      if (apps.isEmpty) {
        return _message('Bugün için uygulama kullanım kaydı bulunamadı.');
      }

      return ScreenTimeUsage(apps: apps);
    },
  );

  Widget _message(String text, [String? action, VoidCallback? onPressed]) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: onPressed, child: Text(action)),
            ],
          ],
        ),
      ),
    );
  }
}
