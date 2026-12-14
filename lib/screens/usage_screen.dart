import 'package:flutter/material.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../legacy/services/screen_time_service.dart';
import '../widgets/gida_widgets.dart';

class UsageScreen extends StatefulWidget {
  const UsageScreen({
    required this.runtime,
    required this.onOpenProfile,
    required this.onOpenPermissions,
    required this.onRefresh,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenPermissions;
  final Future<void> Function() onRefresh;

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  bool _weekly = false;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: GidaPageHeader(
          title: GidaStrings.appUsage,
          onProfile: widget.onOpenProfile,
        ),
      ),
      Expanded(
        child: AnimatedBuilder(
          animation: widget.runtime,
          builder: (context, _) {
            if (!widget.runtime.usageAccessEnabled) {
              return _UsagePermissionRequired(
                onGoToPermissions: widget.onOpenPermissions,
              );
            }
            if (widget.runtime.hasUsageError) {
              return _UsageError(onRetry: widget.onRefresh);
            }
            return RefreshIndicator(
              color: GidaColors.primary,
              onRefresh: widget.onRefresh,
              child: ListView(
                key: PageStorageKey(_weekly ? 'weekly-usage' : 'daily-usage'),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  _ScreenTimeCard(
                    weekly: _weekly,
                    total: widget.runtime.todayTotal,
                    onSelectPeriod: (value) => setState(() => _weekly = value),
                  ),
                  if (_weekly) ...[
                    const SizedBox(height: 16),
                    const _WeeklyUnavailableCard(),
                  ] else ...[
                    const SizedBox(height: 20),
                    GidaSectionHeading(
                      title: GidaStrings.appsAndLimits,
                      trailing: Text(
                        GidaStrings.todaysActivity,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._appRows(widget.runtime).map(
                      (row) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _AppUsageCard(
                          app: row.app,
                          used: row.used,
                          limit: row.limit,
                          limitsKnown: row.limitsKnown,
                          tintIndex: row.tintIndex,
                        ),
                      ),
                    ),
                    if (_appRows(widget.runtime).isEmpty)
                      const _EmptyTodayCard(),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}

class _ScreenTimeCard extends StatelessWidget {
  const _ScreenTimeCard({
    required this.weekly,
    required this.total,
    required this.onSelectPeriod,
  });

  final bool weekly;
  final Duration total;
  final ValueChanged<bool> onSelectPeriod;

  @override
  Widget build(BuildContext context) => GidaSurfaceCard(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                GidaStrings.screenTime,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: GidaColors.surfaceLow,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  _PeriodButton(
                    label: GidaStrings.today,
                    selected: !weekly,
                    onTap: () => onSelectPeriod(false),
                  ),
                  _PeriodButton(
                    label: GidaStrings.thisWeek,
                    selected: weekly,
                    onTap: () => onSelectPeriod(true),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          weekly ? '—' : _formatDuration(total),
          style: Theme.of(
            context,
          ).textTheme.headlineLarge?.copyWith(fontSize: 28),
        ),
        const SizedBox(height: 2),
        Text(
          weekly
              ? GidaStrings.weeklyDataUnavailable
              : GidaStrings.weeklyAverageUnavailable,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

class _PeriodButton extends StatelessWidget {
  const _PeriodButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? GidaColors.primary : Colors.transparent,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? GidaColors.white : GidaColors.onSurfaceVariant,
          ),
        ),
      ),
    ),
  );
}

class _WeeklyUnavailableCard extends StatelessWidget {
  const _WeeklyUnavailableCard();

  @override
  Widget build(BuildContext context) => GidaSurfaceCard(
    padding: const EdgeInsets.all(24),
    border: Border.all(color: GidaColors.outlineVariant),
    child: Column(
      children: [
        const GidaIconBadge(
          icon: Icons.bar_chart,
          background: GidaColors.peach,
          foreground: GidaColors.primary,
          size: 54,
          iconSize: 26,
        ),
        const SizedBox(height: 14),
        Text(
          GidaStrings.thisWeek,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          GidaStrings.weeklyDataUnavailable,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ),
  );
}

class _UsagePermissionRequired extends StatelessWidget {
  const _UsagePermissionRequired({required this.onGoToPermissions});

  final VoidCallback onGoToPermissions;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: GidaSurfaceCard(
          padding: const EdgeInsets.all(22),
          border: Border.all(
            color: GidaColors.error.withValues(alpha: 0.35),
            width: 1.5,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GidaIconBadge(
                icon: Icons.hourglass_disabled,
                background: GidaColors.errorContainer,
                foreground: GidaColors.error,
                size: 54,
                iconSize: 26,
              ),
              const SizedBox(height: 12),
              const GidaStatusPill(
                label: GidaStrings.permissionRequired,
                background: GidaColors.errorContainer,
                foreground: GidaColors.onErrorContainer,
              ),
              const SizedBox(height: 12),
              Text(
                GidaStrings.usageUnavailableTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                GidaStrings.usageUnavailableDescription,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              GidaPrimaryButton(
                label: GidaStrings.openUsagePermissions,
                icon: Icons.arrow_forward,
                onPressed: onGoToPermissions,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _UsageError extends StatelessWidget {
  const _UsageError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sync_problem_outlined, color: GidaColors.error),
          const SizedBox(height: 8),
          const Text(GidaStrings.usageReadError),
          TextButton(
            onPressed: onRetry,
            child: const Text(GidaStrings.tryAgain),
          ),
        ],
      ),
    ),
  );
}

class _EmptyTodayCard extends StatelessWidget {
  const _EmptyTodayCard();

  @override
  Widget build(BuildContext context) => GidaSurfaceCard(
    padding: const EdgeInsets.all(20),
    child: Text(
      GidaStrings.noUsageToday,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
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

  static const _tints = [
    (GidaColors.errorContainer, GidaColors.error),
    (GidaColors.warningContainer, GidaColors.warning),
    (GidaColors.secondaryContainer, GidaColors.secondary),
    (GidaColors.tertiaryContainer, GidaColors.tertiary),
    (GidaColors.peach, GidaColors.primary),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = _tints[tintIndex % _tints.length];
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
        ? GidaStrings.overLimit
        : limit == null
        ? limitsKnown
              ? GidaStrings.unlimited
              : '—'
        : GidaStrings.durationLeft(_formatDuration(remaining));
    final badgeBackground = exceeded
        ? GidaColors.errorContainer
        : (limit != null && remaining <= const Duration(minutes: 15))
        ? GidaColors.warningContainer
        : GidaColors.secondaryContainer;
    final badgeForeground = exceeded
        ? GidaColors.onErrorContainer
        : (limit != null && remaining <= const Duration(minutes: 15))
        ? GidaColors.onWarningContainer
        : GidaColors.onSecondaryContainer;

    return GidaSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              GidaIconBadge(
                icon: _appIcon(app.appName),
                background: palette.$1,
                foreground: palette.$2,
                imageBytes: app.iconPng,
                size: 38,
                iconSize: 21,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.appName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      GidaStrings.durationUsed(_formatDuration(used)),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GidaStatusPill(
                label: badge,
                background: badgeBackground,
                foreground: badgeForeground,
              ),
            ],
          ),
          if (fraction != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: GidaColors.surfaceHigh,
                color: exceeded ? GidaColors.error : palette.$2,
              ),
            ),
            const SizedBox(height: 3),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                GidaStrings.dailyLimitLabel(_formatDuration(limit!)),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ] else if (limit == null && limitsKnown) ...[
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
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

String _formatDuration(Duration value) {
  final minutes = value.inMinutes;
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (hours == 0) return '${remainder}m';
  return '${hours}h ${remainder}m';
}
