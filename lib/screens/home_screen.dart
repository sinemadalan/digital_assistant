import 'package:flutter/material.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../l10n/generated/gida_localizations.dart';
import '../legacy/services/screen_time_service.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.runtime,
    required this.isDark,
    required this.onOpenUsage,
    required this.onOpenPermissions,
    super.key,
  });

  final GidaRuntime runtime;
  final bool isDark;
  final VoidCallback onOpenUsage;
  final VoidCallback onOpenPermissions;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final colors = _HomeColors(isDark);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sectionGap = (constraints.maxHeight * 0.039).clamp(
              16.0,
              30.0,
            );

            return ListView(
              key: const PageStorageKey('gida-home'),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              children: [
                _ProtectionCard(
                  colors: colors,
                  active: runtime.hasRequiredPermissions,
                  onOpenPermissions: onOpenPermissions,
                ),
                SizedBox(height: sectionGap),
                _ScreenTimeCard(
                  runtime: runtime,
                  colors: colors,
                  onTap: onOpenUsage,
                ),
                SizedBox(height: sectionGap - 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        strings.helpfulResources,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: colors.foreground,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _showResources(context, colors),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.accent,
                        minimumSize: const Size(0, 44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      child: Text(strings.viewAll),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                _ResourceCards(
                  colors: colors,
                  onTap: () => _openExampleLink(context),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _showResources(BuildContext context, _HomeColors colors) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? gidaOnboardingNavy : const Color(0xFFF5F7F9),
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.7,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text(
                GidaLocalizations.of(sheetContext).helpfulResources,
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleLarge?.copyWith(color: colors.foreground),
              ),
              const SizedBox(height: 12),
              _ResourceCards(
                colors: colors,
                onTap: () => _openExampleLink(sheetContext),
                singleColumn: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openExampleLink(BuildContext context) async {
    try {
      await runtime.openExternalUrl('https://example.com');
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(GidaLocalizations.of(context).linkCouldNotBeOpened),
        ),
      );
    }
  }
}

class _ProtectionCard extends StatelessWidget {
  const _ProtectionCard({
    required this.colors,
    required this.active,
    required this.onOpenPermissions,
  });

  final _HomeColors colors;
  final bool active;
  final VoidCallback onOpenPermissions;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return _HomeCard(
      colors: colors,
      background: active ? colors.protectionSurface : null,
      border: active ? colors.protectionOutline : null,
      onTap: active ? null : onOpenPermissions,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: [
          GidaIconBadge(
            icon: active ? Icons.verified_user_outlined : Icons.gpp_bad,
            background: active ? colors.protectionTint : colors.warningBadge,
            foreground: active ? colors.accent : Colors.white,
            size: 46,
            iconSize: 23,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      active
                          ? strings.permissionsActive
                          : strings.permissionsOff,
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.foreground,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (active)
                      GidaStatusPill(
                        label: strings.active,
                        icon: Icons.check_rounded,
                        background: colors.protectionTint,
                        foreground: colors.accent,
                        borderColor: colors.protectionOutline,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  active
                      ? strings.permissionsActiveDescription
                      : strings.permissionsOffDescription,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.secondary,
                  ),
                ),
                if (!active) ...[
                  const SizedBox(height: 5),
                  Text(
                    strings.goToPermissions,
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.accent,
                      decoration: TextDecoration.underline,
                      decorationColor: colors.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScreenTimeCard extends StatelessWidget {
  const _ScreenTimeCard({
    required this.runtime,
    required this.colors,
    required this.onTap,
  });

  static const _appColors = [
    Color(0xFF2F7BEA),
    Color(0xFFEF5258),
    Color(0xFF00A797),
  ];

  final GidaRuntime runtime;
  final _HomeColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final caption = textTheme.bodyMedium?.copyWith(color: colors.secondary);
    final canReadUsage = runtime.usageAccessEnabled && !runtime.hasUsageError;
    final usage = canReadUsage
        ? runtime.todayUsage ?? const <AppScreenTime>[]
        : const <AppScreenTime>[];
    final rankedApps =
        usage.where((app) => app.duration > Duration.zero).toList()..sort((
          a,
          b,
        ) {
          final byDuration = b.duration.compareTo(a.duration);
          return byDuration != 0 ? byDuration : a.appName.compareTo(b.appName);
        });
    final topApps = rankedApps.take(_appColors.length).toList();
    final otherTime = rankedApps
        .skip(topApps.length)
        .fold(0, (sum, app) => sum + app.duration.inMicroseconds);
    final total = formatGidaUsageDuration(strings, runtime.todayTotal);
    final limits = {
      for (final app in runtime.dailyLimits ?? const [])
        if (app.dailyLimit > Duration.zero) app.packageName: app.dailyLimit,
    };

    return _HomeCard(
      colors: colors,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      strings.screenTime,
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.secondary,
                        fontSize: 15,
                      ),
                    ),
                    if (canReadUsage)
                      Semantics(
                        label: strings.todayUsageLabel(total),
                        excludeSemantics: true,
                        child: Text(
                          total,
                          style: textTheme.headlineMedium?.copyWith(
                            color: colors.foreground,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 21,
                color: colors.secondary,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (topApps.isEmpty)
            Text(
              runtime.hasUsageError
                  ? strings.usageReadError
                  : canReadUsage
                  ? strings.noUsageToday
                  : strings.turnOnUsageToView,
              style: caption,
            )
          else ...[
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 10,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 2,
                    children: [
                      for (final (index, app) in topApps.indexed)
                        Expanded(
                          flex: app.duration.inMicroseconds,
                          child: ColoredBox(color: _appColors[index]),
                        ),
                      if (otherTime > 0)
                        Expanded(
                          flex: otherTime,
                          child: ColoredBox(color: colors.track),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            for (final (index, app) in topApps.indexed) ...[
              if (index > 0) const SizedBox(height: 10),
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: _appColors[index],
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 10),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      app.appName,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.foreground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: Text(
                      formatGidaUsageDuration(strings, app.duration),
                      textAlign: TextAlign.end,
                      style: caption?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ],
          if (canReadUsage &&
              runtime.todayUsage != null &&
              limits.isNotEmpty) ...[
            const SizedBox(height: 12),
            _LimitProgress(
              colors: colors,
              total: limits.values.fold(
                Duration.zero,
                (sum, limit) => sum + limit,
              ),
              used: usage
                  .where((app) => limits.containsKey(app.packageName))
                  .fold(Duration.zero, (sum, app) => sum + app.duration),
            ),
          ],
        ],
      ),
    );
  }
}

class _LimitProgress extends StatelessWidget {
  const _LimitProgress({
    required this.colors,
    required this.total,
    required this.used,
  });

  final _HomeColors colors;
  final Duration total;
  final Duration used;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final caption = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: colors.secondary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: (used.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0),
          minHeight: 4,
          borderRadius: BorderRadius.circular(8),
          color: colors.accent,
          backgroundColor: colors.track,
          stopIndicatorRadius: 0,
          trackGap: 0,
          semanticsLabel: strings.limitedApps,
        ),
        const SizedBox(height: 5),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 2,
          children: [
            Text(
              strings.limitedUsageLabel(
                formatGidaDuration(strings, used),
                formatGidaDuration(strings, total),
              ),
              style: caption,
            ),
            Text(
              strings.limitedApps,
              style: caption?.copyWith(color: colors.accent),
            ),
          ],
        ),
      ],
    );
  }
}

class _ResourceCards extends StatelessWidget {
  const _ResourceCards({
    required this.colors,
    required this.onTap,
    this.singleColumn = false,
  });

  final _HomeColors colors;
  final VoidCallback onTap;
  final bool singleColumn;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final wellness = colors.isDark
        ? const (
            surface: Color(0xFF172D4B),
            border: Color(0xFF355585),
            badge: Color(0xFF24436D),
            ink: Color(0xFF9DBDFF),
          )
        : const (
            surface: Color(0xFFEFF6FF),
            border: Color(0xFFD5E6FC),
            badge: Color(0xFFDCEAFF),
            ink: Color(0xFF2257BF),
          );
    final safety = colors.isDark
        ? const (
            surface: Color(0xFF342D29),
            border: Color(0xFF735333),
            badge: Color(0xFF523C2A),
            ink: Color(0xFFFFC67C),
          )
        : const (
            surface: Color(0xFFFFF8EC),
            border: Color(0xFFF3D48A),
            badge: Color(0xFFFFEEC8),
            ink: Color(0xFF9B4B05),
          );
    final support = colors.isDark
        ? const (
            surface: Color(0xFF12383D),
            border: Color(0xFF316A68),
            badge: Color(0xFF1B5656),
            ink: Color(0xFF86ECCF),
          )
        : const (
            surface: Color(0xFFDCF6F0),
            border: Color(0xFF9ADFCF),
            badge: Color(0xFFBDEFE4),
            ink: Color(0xFF006F66),
          );
    final titleStyle = textTheme.titleMedium?.copyWith(
      color: colors.foreground,
      fontSize: 14,
      fontWeight: FontWeight.w800,
      height: 1.25,
    );
    final descriptionStyle = textTheme.bodySmall?.copyWith(
      color: colors.secondary,
      fontSize: 13,
    );

    Widget resource({
      required String title,
      required String description,
      required String source,
      required IconData icon,
      required ({Color surface, Color border, Color badge, Color ink}) palette,
    }) => _HomeCard(
      colors: colors,
      background: palette.surface,
      border: palette.border,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GidaIconBadge(
                  icon: icon,
                  background: palette.badge,
                  foreground: palette.ink,
                  size: 30,
                  iconSize: 17,
                  radius: 9,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: titleStyle)),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(child: Text(description, style: descriptionStyle)),
            const SizedBox(height: 8),
            Text(
              source,
              style: textTheme.labelSmall?.copyWith(
                color: palette.ink,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.25,
              ),
            ),
          ],
        ),
      ),
    );

    final wellnessCard = resource(
      title: strings.healthyScreenHabits,
      description: strings.healthyScreenHabitsDescription,
      source: 'COMMON SENSE',
      icon: Icons.self_improvement_rounded,
      palette: wellness,
    );
    final safetyCard = resource(
      title: strings.handlingOnlineDrama,
      description: strings.handlingOnlineDramaDescription,
      source: 'STOPBULLYING.GOV',
      icon: Icons.chat_outlined,
      palette: safety,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide =
                !singleColumn &&
                constraints.maxWidth >= 320 &&
                MediaQuery.textScalerOf(context).scale(16) <= 20;
            if (sideBySide) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Expanded(child: wellnessCard),
                    Expanded(child: safetyCard),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                IntrinsicHeight(child: wellnessCard),
                IntrinsicHeight(child: safetyCard),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _HomeCard(
          colors: colors,
          background: support.surface,
          border: support.border,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          onTap: onTap,
          child: Row(
            children: [
              GidaIconBadge(
                icon: Icons.support_agent_rounded,
                background: support.badge,
                foreground: support.ink,
                size: 42,
                iconSize: 21,
                radius: 13,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(strings.someoneToTalkTo, style: titleStyle),
                    Text(
                      strings.someoneToTalkToDescription,
                      style: descriptionStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.open_in_new_rounded, size: 17, color: support.ink),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.colors,
    required this.child,
    required this.padding,
    this.background,
    this.border,
    this.onTap,
  });

  final _HomeColors colors;
  final Widget child;
  final EdgeInsets padding;
  final Color? background;
  final Color? border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(18));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: colors.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D1B3852),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: background ?? colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: border ?? colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _HomeColors {
  const _HomeColors(this.isDark);

  final bool isDark;

  Color get foreground => isDark ? const Color(0xFFF4F8FF) : gidaOnboardingNavy;
  Color get secondary =>
      isDark ? const Color(0xFFBAC9DC) : const Color(0xFF526580);
  Color get accent =>
      isDark ? const Color(0xFF80E4CD) : const Color(0xFF007C66);
  Color get protectionSurface =>
      isDark ? const Color(0xFF224C40) : const Color(0xFFEAF8EF);
  Color get protectionTint =>
      isDark ? const Color(0xFF2B5B4D) : const Color(0xFFD9F4E5);
  Color get protectionOutline =>
      isDark ? const Color(0xFF518975) : const Color(0xFFB9E5CF);
  Color get warningBadge =>
      isDark ? const Color(0xFFB04443) : const Color(0xFFAB3639);
  Color get track => isDark ? const Color(0xFF3A4E66) : const Color(0xFFE2EAF0);
  Color get card => isDark ? const Color(0xFF182D47) : Colors.white;
  Color get outline =>
      isDark ? const Color(0xFF334C66) : const Color(0xFFE8EEF3);
}
