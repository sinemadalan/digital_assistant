import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/screen_time_service.dart';

const _ink = Color(0xFF17243A);
const _muted = Color(0xFF546680);
const _line = Color(0xFFE1E8F1);
const _track = Color(0xFFEAF0F6);
const _colors = [
  Color(0xFF315BDE),
  Color(0xFF008878),
  Color(0xFF7955C7),
  Color(0xFFB96213),
  Color(0xFF207AA5),
];

class ScreenTimeUsage extends StatelessWidget {
  const ScreenTimeUsage({super.key, required this.apps});

  final List<AppScreenTime> apps;

  @override
  Widget build(BuildContext context) {
    final total = apps.fold(Duration.zero, (sum, app) => sum + app.duration);
    final chartApps = apps.take(_colors.length).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          itemCount: apps.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _UsageSummary(total: total, chartApps: chartApps),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Uygulamalar',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: _ink,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${apps.length} uygulama',
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
              );
            }

            final app = apps[index - 1];
            final longest = apps.first.duration.inMilliseconds;
            return _UsageRow(
              key: ValueKey(app.packageName),
              app: app,
              color: index <= _colors.length ? _colors[index - 1] : _muted,
              share: longest > 0 ? app.duration.inMilliseconds / longest : 0,
            );
          },
        ),
      ),
    );
  }
}

class _UsageSummary extends StatelessWidget {
  const _UsageSummary({required this.total, required this.chartApps});

  final Duration total;
  final List<AppScreenTime> chartApps;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9FF),
        border: Border.all(color: const Color(0xFFDDE7F8)),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bugünkü toplam',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatScreenTime(total),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 36,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5EDFF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: Color(0xFF315BDE),
                  size: 23,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'En çok kullanılan ${chartApps.length} uygulama',
            style: const TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          _UsageChart(apps: chartApps),
        ],
      ),
    );
  }
}

class _UsageChart extends StatelessWidget {
  const _UsageChart({required this.apps});

  static const _intervals = 4;
  static const _axisStyle = TextStyle(fontSize: 10, color: _muted);

  final List<AppScreenTime> apps;

  @override
  Widget build(BuildContext context) {
    final maxMillis = apps.first.duration.inMilliseconds;
    const stepsInSeconds = [
      1,
      5,
      10,
      15,
      30,
      60,
      120,
      300,
      600,
      900,
      1800,
      3600,
      7200,
      10800,
      21600,
      43200,
    ];
    final tick = stepsInSeconds.firstWhere(
      (seconds) => seconds * 1000 * _intervals >= maxMillis,
      orElse: () => stepsInSeconds.last,
    );
    final ceiling = tick * 1000 * _intervals;
    final labelHeight = MediaQuery.textScalerOf(context).scale(10) + 5;
    final plotHeight = math.max(122.0, labelHeight * _intervals);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: [
              SizedBox(
                height: plotHeight + labelHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: labelHeight / 2),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (var line = 0; line <= _intervals; line++)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: (plotHeight - 1) * line / _intervals,
                          child: const Divider(
                            height: 1,
                            thickness: 1,
                            color: _line,
                          ),
                        ),
                      Row(
                        children: [
                          for (var index = 0; index < apps.length; index++)
                            Expanded(
                              child: Tooltip(
                                message:
                                    '${apps[index].appName} · '
                                    '${formatScreenTime(apps[index].duration)}',
                                triggerMode: TooltipTriggerMode.tap,
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    widthFactor: 0.62,
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          maxWidth: 36,
                                        ),
                                        width: double.infinity,
                                        height: math.max(
                                          2.0,
                                          plotHeight *
                                              apps[index]
                                                  .duration
                                                  .inMilliseconds /
                                              ceiling,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _colors[index],
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(6),
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final app in apps)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          app.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: _axisStyle,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: plotHeight + labelHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var line = _intervals; line > 0; line--)
                Text(
                  formatScreenTime(
                    Duration(seconds: line * tick),
                    compact: true,
                  ),
                  style: _axisStyle,
                ),
              const Text('0', style: _axisStyle),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    super.key,
    required this.app,
    required this.color,
    required this.share,
  });

  final AppScreenTime app;
  final Color color;
  final double share;

  @override
  Widget build(BuildContext context) {
    final icon = app.iconPng;
    final iconFallback = Icon(Icons.apps_rounded, color: color, size: 20);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: icon == null
                    ? iconFallback
                    : Image.memory(
                        icon,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => iconFallback,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            app.appName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatScreenTime(app.duration),
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: share,
                        backgroundColor: _track,
                        color: color,
                        minHeight: 4,
                        stopIndicatorRadius: 0,
                        trackGap: 0,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1, color: _line),
      ],
    );
  }
}

String formatScreenTime(Duration duration, {bool compact = false}) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours > 0) {
    return compact && minutes == 0 ? '$hours sa' : '$hours sa $minutes dk';
  }
  if (minutes > 0) return '$minutes dk';
  if (duration.inSeconds == 0) return '1 sn’den az';
  return '${duration.inSeconds} sn';
}
