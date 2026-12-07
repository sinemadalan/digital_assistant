import 'package:flutter/material.dart';

import '../services/screen_time_service.dart';
import '../ui/screen_time_usage.dart';

const _ink = Color(0xFF17243A);
const _muted = Color(0xFF546680);
const _blue = Color(0xFF315BDE);
const _line = Color(0xFFDFE6F1);
const _warning = Color(0xFF9A3C18);

class UsageLimitsPage extends StatefulWidget {
  const UsageLimitsPage({super.key});

  @override
  State<UsageLimitsPage> createState() => _UsageLimitsPageState();
}

class _UsageLimitsPageState extends State<UsageLimitsPage>
    with WidgetsBindingObserver {
  final _service = const ScreenTimeService();
  late Stream<List<AppUsageLimit>?> _limits;
  late Future<Map<String, Duration>?> _usage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _limits = _service.watchUsageLimits();
    _usage = _service.getTodayUsageDurations();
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
      _reloadUsage();
    }
  }

  void _reloadUsage() {
    final usage = _service.getTodayUsageDurations();
    setState(() {
      _usage = usage;
    });
  }

  Future<void> _refresh({required bool reconnect}) async {
    setState(() {
      _usage = _service.getTodayUsageDurations();
      if (reconnect) _limits = _service.watchUsageLimits();
    });
    if (reconnect) return; // Listening to the limits stream requests a refresh.
    try {
      await _service.refreshUsageLimits();
    } catch (_) {
      if (mounted) _showMessage('Limitler yenilenemedi.');
    }
  }

  Future<void> _openSettings() async {
    try {
      await _service.openUsageAccessSettings();
    } catch (_) {
      if (mounted) _showMessage('Kullanım erişimi ayarları açılamadı.');
    }
  }

  void _showMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppUsageLimit>?>(
      stream: _limits,
      builder: (context, snapshot) {
        final reconnect = snapshot.connectionState == ConnectionState.done;
        return Scaffold(
          backgroundColor: const Color(0xFFF6F8FC),
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            foregroundColor: _ink,
            title: const Text('Kullanım Limitleri'),
            actions: [
              IconButton(
                tooltip: 'Limitleri yenile',
                onPressed: () => _refresh(reconnect: reconnect),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: FutureBuilder<Map<String, Duration>?>(
              future: _usage,
              builder: (context, usage) => _buildLimits(snapshot, usage),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLimits(
    AsyncSnapshot<List<AppUsageLimit>?> snapshot,
    AsyncSnapshot<Map<String, Duration>?> usageSnapshot,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    final limits = snapshot.data;
    if (snapshot.hasError || limits == null) {
      return _LimitsMessage(
        icon: Icons.sync_problem_rounded,
        title: 'Limit bilgisi alınamadı',
        description: 'Bağlantınızı kontrol edip yeniden deneyin.',
        action: FilledButton(
          onPressed: () => _refresh(
            reconnect: snapshot.connectionState == ConnectionState.done,
          ),
          child: const Text('Tekrar dene'),
        ),
      );
    }
    if (limits.isEmpty) {
      return const _LimitsMessage(
        icon: Icons.timelapse_rounded,
        title: 'Etkin kullanım limiti yok',
        description: 'Tanımlanan günlük limitler burada görünür.',
      );
    }

    final usage = usageSnapshot.data;
    final exceeded = usage == null
        ? 0
        : limits
              .where(
                (app) =>
                    (usage[app.packageName] ?? Duration.zero) > app.dailyLimit,
              )
              .length;
    final waiting = usageSnapshot.connectionState == ConnectionState.waiting;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          itemCount: limits.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LimitsSummary(count: limits.length, exceeded: exceeded),
                  if (waiting && usage == null) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(
                      semanticsLabel: 'Bugünkü kullanım okunuyor',
                    ),
                  ],
                  if (!waiting && usage == null) ...[
                    const SizedBox(height: 16),
                    Text(
                      usageSnapshot.hasError
                          ? 'Bugünkü kullanım okunamadı.'
                          : 'Kullanımınızı görmek için kullanım erişimine izin verin.',
                      style: const TextStyle(color: _ink),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: usageSnapshot.hasError
                          ? _reloadUsage
                          : _openSettings,
                      child: Text(
                        usageSnapshot.hasError
                            ? 'Tekrar dene'
                            : 'Kullanım erişimini aç',
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              );
            }
            final limit = limits[index - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LimitCard(
                key: ValueKey(limit.packageName),
                limit: limit,
                used: usage == null
                    ? null
                    : usage[limit.packageName] ?? Duration.zero,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LimitsSummary extends StatelessWidget {
  const _LimitsSummary({required this.count, required this.exceeded});

  final int count;
  final int exceeded;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bugün',
                  style: TextStyle(color: _muted, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '$count etkin limit',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                if (exceeded > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    '$exceeded limit aşıldı',
                    style: const TextStyle(
                      color: _warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.timelapse_rounded, size: 26, color: _muted),
        ],
      ),
    );
  }
}

class _LimitCard extends StatelessWidget {
  const _LimitCard({super.key, required this.limit, required this.used});

  final AppUsageLimit limit;
  final Duration? used;

  @override
  Widget build(BuildContext context) {
    final usage = used;
    final filled = usage != null && usage >= limit.dailyLimit;
    final progress = usage == null
        ? null
        : (usage.inMilliseconds / limit.dailyLimit.inMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble();
    final icon = limit.iconPng;
    const fallbackIcon = Icon(Icons.apps_rounded, color: _blue, size: 22);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: filled ? const Color(0xFFF1D6CA) : _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDF2FF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: icon == null
                    ? fallbackIcon
                    : Image.memory(
                        icon,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => fallbackIcon,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      limit.appName,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Günlük limit · ${formatScreenTime(limit.dailyLimit, compact: true)}',
                      style: const TextStyle(color: _muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (usage != null && progress != null) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: progress,
              semanticsLabel: 'Limit kullanımı',
              backgroundColor: const Color(0xFFEAF0F8),
              color: filled ? const Color(0xFFB54A26) : _blue,
              borderRadius: BorderRadius.circular(6),
              minHeight: 7,
              trackGap: 0,
              stopIndicatorRadius: 0,
            ),
            const SizedBox(height: 9),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${usage == Duration.zero ? '0 dk' : formatScreenTime(usage, compact: true)} kullanıldı',
                    style: const TextStyle(color: _muted),
                  ),
                ),
                if (!filled) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${formatScreenTime(limit.dailyLimit - usage, compact: true)} kaldı',
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        color: Color(0xFF263F8E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (filled) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEFE7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: _warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        usage > limit.dailyLimit
                            ? 'Günlük limitinizi aştınız'
                            : 'Günlük limitiniz doldu',
                        style: const TextStyle(
                          color: _warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _LimitsMessage extends StatelessWidget {
  const _LimitsMessage({
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: const Color(0xFFE8EEFF),
              foregroundColor: _blue,
              child: Icon(icon, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted),
            ),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}
