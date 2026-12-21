import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../legacy/services/screen_time_service.dart';
import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';

class UsageScreen extends StatefulWidget {
  const UsageScreen({
    required this.runtime,
    required this.onOpenPermissions,
    required this.onRefresh,
    required this.isDark,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onOpenPermissions;
  final Future<void> Function() onRefresh;
  final bool isDark;

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  bool _weekly = false;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final colors = _UsageColors(widget.isDark);
    final iconBrightness = widget.isDark ? Brightness.light : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: widget.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: colors.background,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
      child: Scaffold(
        backgroundColor: colors.background,
        body: CustomPaint(
          painter: GidaOnboardingBackground(
            isDark: widget.isDark,
            compactShield: true,
          ),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: widget.isDark ? null : const Color(0xAFFFFFFF),
                    border: Border(bottom: BorderSide(color: colors.outline)),
                  ),
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 20, 16),
                      child: Row(
                        children: [
                          BackButton(color: colors.foreground),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                strings.appUsage,
                                style: Theme.of(context).textTheme.headlineLarge
                                    ?.copyWith(
                                      color: colors.foreground,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: AnimatedBuilder(
                        animation: widget.runtime,
                        builder: (context, _) => _buildContent(context, colors),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, _UsageColors colors) {
    if (!widget.runtime.usageAccessEnabled) {
      return _UsagePermissionRequired(
        colors: colors,
        onGoToPermissions: widget.onOpenPermissions,
      );
    }
    if (widget.runtime.hasUsageError) {
      return _UsageError(colors: colors, onRetry: widget.onRefresh);
    }

    final strings = GidaLocalizations.of(context);
    final rows = _weekly
        ? const <_AppUsageDisplay>[]
        : _appRows(widget.runtime);
    return RefreshIndicator(
      color: colors.accent,
      backgroundColor: colors.card,
      onRefresh: widget.onRefresh,
      child: ListView(
        key: PageStorageKey(_weekly ? 'weekly-usage' : 'daily-usage'),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        children: [
          _ScreenTimeCard(
            colors: colors,
            weekly: _weekly,
            total: widget.runtime.todayTotal,
            apps: widget.runtime.todayUsage ?? const [],
            onSelectPeriod: (value) => setState(() => _weekly = value),
          ),
          if (_weekly) ...[
            const SizedBox(height: 16),
            _WeeklyUnavailableCard(colors: colors),
          ] else ...[
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    strings.appsAndLimits,
                    style: colors.heading(context),
                  ),
                ),
                Text(
                  strings.todaysActivity,
                  style: colors.secondaryText(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...rows.map(
              (row) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AppUsageCard(
                  colors: colors,
                  app: row.app,
                  used: row.used,
                  limit: row.limit,
                  limitsKnown: row.limitsKnown,
                  tintIndex: row.tintIndex,
                ),
              ),
            ),
            if (rows.isEmpty)
              _UsageCard(
                colors: colors,
                padding: const EdgeInsets.all(20),
                child: Text(
                  strings.noUsageToday,
                  textAlign: TextAlign.center,
                  style: colors.secondaryText(context),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ScreenTimeCard extends StatelessWidget {
  const _ScreenTimeCard({
    required this.colors,
    required this.weekly,
    required this.total,
    required this.apps,
    required this.onSelectPeriod,
  });

  final _UsageColors colors;
  final bool weekly;
  final Duration total;
  final List<AppScreenTime> apps;
  final ValueChanged<bool> onSelectPeriod;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final chartApps = weekly
        ? const <AppScreenTime>[]
        : apps.where((app) => app.duration > Duration.zero).take(4).toList();
    return _UsageCard(
      colors: colors,
      padding: const EdgeInsets.all(14),
      prominent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    strings.screenTime,
                    style: colors.heading(context),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.track,
                    border: Border.all(color: colors.outline),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: _PeriodButton(
                            colors: colors,
                            label: strings.today,
                            selected: !weekly,
                            onTap: () => onSelectPeriod(false),
                          ),
                        ),
                        Flexible(
                          child: _PeriodButton(
                            colors: colors,
                            label: strings.thisWeek,
                            selected: weekly,
                            onTap: () => onSelectPeriod(true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            weekly ? '—' : formatGidaUsageDuration(strings, total),
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              color: colors.foreground,
              fontSize: 36,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            weekly
                ? strings.weeklyDataUnavailable
                : strings.weeklyAverageUnavailable,
            style: colors.secondaryText(context),
          ),
          if (chartApps.isNotEmpty) ...[
            const SizedBox(height: 16),
            _UsageChart(colors: colors, apps: chartApps),
          ],
        ],
      ),
    );
  }
}

class _PeriodButton extends StatelessWidget {
  const _PeriodButton({
    required this.colors,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final _UsageColors colors;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Material(
      color: selected ? colors.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? colors.onAccent : colors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _UsageChart extends StatelessWidget {
  const _UsageChart({required this.colors, required this.apps});

  final _UsageColors colors;
  final List<AppScreenTime> apps;

  static const _barColors = [
    Color(0xFF387DE9),
    Color(0xFFF0444E),
    Color(0xFF00A99F),
    Color(0xFFF6A411),
  ];
  static const _plotHeight = 84.0;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final longest = apps
        .map((app) => app.duration.inMicroseconds)
        .reduce(math.max);

    // The same app names and durations are announced in the list below.
    return ExcludeSemantics(
      child: Column(
        children: [
          Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _plotHeight,
                child: CustomPaint(painter: _ChartGrid(colors.outline)),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (index, app) in apps.indexed)
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatGidaUsageDuration(strings, app.duration),
                            textAlign: TextAlign.center,
                            style: style?.copyWith(
                              color: colors.foreground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FractionallySizedBox(
                            widthFactor: 0.68,
                            child: Center(
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 48),
                                width: double.infinity,
                                height:
                                    _plotHeight *
                                    app.duration.inMicroseconds /
                                    longest,
                                decoration: BoxDecoration(
                                  color: _barColors[index],
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final app in apps)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      app.appName,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style?.copyWith(color: colors.muted),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChartGrid extends CustomPainter {
  const _ChartGrid(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final y in [0.5, size.height / 2]) {
      for (double x = 0; x < size.width; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, size.width), y),
          paint,
        );
      }
    }
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ChartGrid oldDelegate) => color != oldDelegate.color;
}

class _WeeklyUnavailableCard extends StatelessWidget {
  const _WeeklyUnavailableCard({required this.colors});

  final _UsageColors colors;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final accent = colors.tint(
      const Color(0xFF255A9C),
      const Color(0xFF92C6FF),
    );
    return _UsageCard(
      colors: colors,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          GidaIconBadge(
            icon: Icons.bar_chart,
            background: accent.$1,
            foreground: accent.$2,
            size: 54,
            iconSize: 26,
            radius: 15,
          ),
          const SizedBox(height: 14),
          Text(
            strings.thisWeek,
            textAlign: TextAlign.center,
            style: colors.heading(context),
          ),
          const SizedBox(height: 6),
          Text(
            strings.weeklyDataUnavailable,
            textAlign: TextAlign.center,
            style: colors.secondaryText(context),
          ),
        ],
      ),
    );
  }
}

class _UsagePermissionRequired extends StatelessWidget {
  const _UsagePermissionRequired({
    required this.colors,
    required this.onGoToPermissions,
  });

  final _UsageColors colors;
  final VoidCallback onGoToPermissions;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: _UsageCard(
            colors: colors,
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GidaIconBadge(
                  icon: Icons.hourglass_disabled,
                  background: colors.danger.$1,
                  foreground: colors.danger.$2,
                  size: 54,
                  iconSize: 26,
                  radius: 15,
                ),
                const SizedBox(height: 12),
                GidaStatusPill(
                  label: strings.permissionRequired,
                  background: colors.danger.$1,
                  foreground: colors.danger.$2,
                ),
                const SizedBox(height: 12),
                Text(
                  strings.usageUnavailableTitle,
                  textAlign: TextAlign.center,
                  style: colors.heading(context),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.usageUnavailableDescription,
                  textAlign: TextAlign.center,
                  style: colors.secondaryText(context),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onGoToPermissions,
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  iconAlignment: IconAlignment.end,
                  label: Text(
                    strings.openUsagePermissions,
                    textAlign: TextAlign.center,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UsageError extends StatelessWidget {
  const _UsageError({required this.colors, required this.onRetry});

  final _UsageColors colors;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: _UsageCard(
          colors: colors,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sync_problem_outlined, color: colors.danger.$2),
              const SizedBox(height: 8),
              Text(
                strings.usageReadError,
                textAlign: TextAlign.center,
                style: colors.heading(context),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: colors.action),
                onPressed: onRetry,
                child: Text(strings.tryAgain),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppUsageDisplay {
  const _AppUsageDisplay({
    required this.app,
    required this.used,
    required this.limit,
    required this.limitsKnown,
    required this.tintIndex,
  });

  final AppScreenTime app;
  final Duration used;
  final Duration? limit;
  final bool limitsKnown;
  final int tintIndex;
}

List<_AppUsageDisplay> _appRows(GidaRuntime runtime) {
  final usage = runtime.todayUsage ?? const <AppScreenTime>[];
  final limits = runtime.dailyLimits ?? const <AppUsageLimit>[];
  final byPackage = <String, AppUsageLimit>{
    for (final limit in limits) limit.packageName: limit,
  };
  final rows = <_AppUsageDisplay>[];
  final seen = <String>{};

  for (final app in usage) {
    final limit = byPackage[app.packageName];
    rows.add(
      _AppUsageDisplay(
        app: app,
        used: app.duration,
        limit: limit?.dailyLimit,
        limitsKnown: runtime.limitsLoaded,
        tintIndex: rows.length,
      ),
    );
    seen.add(app.packageName);
  }
  for (final limit in limits) {
    if (seen.contains(limit.packageName)) continue;
    rows.add(
      _AppUsageDisplay(
        app: AppScreenTime(
          packageName: limit.packageName,
          appName: limit.appName,
          duration: Duration.zero,
          iconPng: limit.iconPng,
        ),
        used: Duration.zero,
        limit: limit.dailyLimit,
        limitsKnown: runtime.limitsLoaded,
        tintIndex: rows.length,
      ),
    );
  }
  return rows;
}

class _AppUsageCard extends StatelessWidget {
  const _AppUsageCard({
    required this.colors,
    required this.app,
    required this.used,
    required this.limit,
    required this.limitsKnown,
    required this.tintIndex,
  });

  final _UsageColors colors;
  final AppScreenTime app;
  final Duration used;
  final Duration? limit;
  final bool limitsKnown;
  final int tintIndex;

  static const _tints = [
    (Color(0xFFC32D42), Color(0xFFFF9CA8)),
    (Color(0xFF545D72), Color(0xFFB3BCD3)),
    (Color(0xFF087D77), Color(0xFF5CDDD3)),
    (Color(0xFF94600B), Color(0xFFFCC466)),
    (Color(0xFF255A9C), Color(0xFF92C6FF)),
  ];

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final tint = _tints[tintIndex % _tints.length];
    final palette = colors.tint(tint.$1, tint.$2);
    final exceeded = limit != null && used > limit!;
    final remaining = limit == null
        ? Duration.zero
        : (limit! - used).isNegative
        ? Duration.zero
        : limit! - used;
    final fraction = limit == null || limit!.inMilliseconds == 0
        ? null
        : (used.inMilliseconds / limit!.inMilliseconds).clamp(0.0, 1.0);
    final badge = exceeded
        ? strings.overLimit
        : limit == null
        ? limitsKnown
              ? strings.unlimited
              : '—'
        : strings.durationLeft(formatGidaUsageDuration(strings, remaining));
    final status = exceeded
        ? colors.danger
        : limit != null && remaining <= const Duration(minutes: 15)
        ? colors.tint(const Color(0xFF107640), const Color(0xFF52E3A0))
        : colors.tint(const Color(0xFF087D77), const Color(0xFF5CDDD3));
    final usedLabel = strings.durationUsed(
      formatGidaUsageDuration(strings, used),
    );
    final details = fraction == null
        ? usedLabel
        : '$usedLabel • ${strings.dailyLimitLabel(formatGidaDuration(strings, limit!))}';

    return _UsageCard(
      colors: colors,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            Row(
              children: [
                GidaIconBadge(
                  icon: _appIcon(app.appName),
                  background: palette.$1,
                  foreground: palette.$2,
                  imageBytes: app.iconPng,
                  size: 44,
                  iconSize: 23,
                  radius: 12,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.appName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: colors.foreground, height: 1.2),
                      ),
                      const SizedBox(height: 3),
                      Text(details, style: colors.secondaryText(context)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.42,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: status.$1,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (exceeded) ...[
                        Icon(Icons.warning_rounded, color: status.$2, size: 14),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          badge,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: status.$2,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (fraction != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: fraction,
                minHeight: 3,
                borderRadius: BorderRadius.circular(999),
                backgroundColor: colors.track,
                color: exceeded ? colors.danger.$2 : palette.$2,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.colors,
    required this.padding,
    required this.child,
    this.prominent = false,
  });

  final _UsageColors colors;
  final EdgeInsets padding;
  final Widget child;
  final bool prominent;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: colors.card,
      gradient: colors.isDark
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                prominent ? const Color(0xD9153A51) : const Color(0xDB153149),
                colors.card,
              ],
            )
          : null,
      border: Border.all(
        color: prominent && colors.isDark
            ? const Color(0xAA259591)
            : colors.outline,
      ),
      borderRadius: BorderRadius.circular(prominent ? 19 : 16),
      boxShadow: [
        BoxShadow(
          color: colors.isDark
              ? const Color(0x26010113)
              : const Color(0x14182E55),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
}

class _UsageColors {
  const _UsageColors(this.isDark);

  final bool isDark;

  Color get background => isDark ? gidaOnboardingNavy : const Color(0xFFF3F6FA);
  Color get card => isDark ? const Color(0xE6112741) : Colors.white;
  Color get foreground => isDark ? const Color(0xFFF4F8FF) : gidaOnboardingNavy;
  Color get muted => isDark ? const Color(0xFFABBDD3) : const Color(0xFF526582);
  Color get outline =>
      isDark ? const Color(0xFF37536E) : const Color(0xFFDBE2ED);
  Color get track => isDark ? const Color(0xFF243D59) : const Color(0xFFEEF1F7);
  Color get accent => isDark ? gidaOnboardingTeal : gidaOnboardingNavy;
  Color get onAccent => isDark ? gidaOnboardingNavy : Colors.white;
  Color get action => isDark ? const Color(0xFF71E5DB) : gidaOnboardingNavy;
  (Color, Color) get danger =>
      tint(const Color(0xFFC52337), const Color(0xFFFFA1AC));

  (Color, Color) tint(Color light, Color dark) {
    final color = isDark ? dark : light;
    return (color.withValues(alpha: isDark ? 0.20 : 0.12), color);
  }

  TextStyle? heading(BuildContext context) =>
      Theme.of(context).textTheme.titleLarge?.copyWith(color: foreground);

  TextStyle? secondaryText(BuildContext context) => Theme.of(
    context,
  ).textTheme.bodySmall?.copyWith(color: muted, fontSize: 13);
}

IconData _appIcon(String name) {
  final normalized = name.toLowerCase();
  if (normalized.contains('tiktok')) return Icons.music_video;
  if (normalized.contains('instagram')) return Icons.photo_camera_outlined;
  if (normalized.contains('youtube')) return Icons.play_circle_outline;
  if (normalized.contains('discord')) return Icons.chat_outlined;
  if (normalized.contains('spotify')) return Icons.headphones_outlined;
  return Icons.apps;
}
