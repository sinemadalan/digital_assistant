import 'package:flutter/material.dart';

import '../services/screen_time_service.dart';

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
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    final usage = _service.getTodayUsage();
    setState(() {
      _usage = usage;
    });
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
      appBar: AppBar(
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
        child: FutureBuilder<List<AppScreenTime>?>(
          future: _usage,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _message(
                'Ekran süresi okunamadı.',
                'Tekrar dene',
                _refresh,
              );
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

            return ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: apps.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text(
                      'Bugünkü kullanım',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  );
                }

                final app = apps[index - 1];
                return ListTile(
                  key: ValueKey(app.packageName),
                  title: Text(app.appName),
                  trailing: Text(_formatDuration(app.duration)),
                );
              },
            );
          },
        ),
      ),
    );
  }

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

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) return '$hours sa $minutes dk';
    if (minutes > 0) return '$minutes dk';
    if (duration.inSeconds == 0) return '1 sn’den az';
    return '${duration.inSeconds} sn';
  }
}
