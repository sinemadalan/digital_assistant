import 'package:flutter/material.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../l10n/generated/gida_localizations.dart';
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
    final textTheme = Theme.of(context).textTheme;
    final colors = _HomeColors(isDark);
    final sectionStyle = textTheme.titleLarge?.copyWith(
      color: colors.foreground,
      fontSize: 17,
      fontWeight: FontWeight.w800,
    );
    final protectionActive = runtime.hasRequiredPermissions;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: ListView(
          key: const PageStorageKey('gida-home'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          children: [
            _HomeCard(
              colors: colors,
              title: protectionActive
                  ? strings.permissionsActive
                  : strings.permissionsOff,
              description: protectionActive
                  ? strings.permissionsActiveDescription
                  : strings.permissionsOffDescription,
              icon: protectionActive ? Icons.verified_user : Icons.gpp_bad,
              badgeColor: protectionActive
                  ? colors.protectionBadge
                  : colors.warningBadge,
              iconColor: Colors.white,
              badgeSize: 46,
              verticalPadding: 14,
              gradient: protectionActive
                  ? colors.protectionGradient
                  : colors.warningGradient,
              outline: protectionActive
                  ? colors.protectionOutline
                  : colors.warningOutline,
              footer: protectionActive ? null : strings.goToPermissions,
              onTap: protectionActive ? null : onOpenPermissions,
            ),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(strings.activity, style: sectionStyle),
            ),
            const SizedBox(height: 9),
            _HomeCard(
              colors: colors,
              title: strings.appUsageAndLimits,
              detail: _UsagePreview(runtime: runtime, colors: colors),
              icon: Icons.bar_chart_rounded,
              badgeColor: isDark
                  ? const Color(0xFF12464F)
                  : const Color(0xFFDDF4F5),
              badgeRadius: isDark ? 13 : null,
              verticalPadding: 8,
              outline: isDark ? const Color(0x8A248597) : null,
              trailing: Icons.chevron_right_rounded,
              outlinedTrailing: true,
              onTap: onOpenUsage,
            ),
            const SizedBox(height: 11),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 2,
              children: [
                Semantics(
                  header: true,
                  child: Text(strings.helpfulResources, style: sectionStyle),
                ),
                TextButton(
                  onPressed: () => _showResources(context, colors),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.accent,
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(strings.viewAll),
                ),
              ],
            ),
            const SizedBox(height: 2),
            ..._resourceCards(context, colors),
          ],
        ),
      ),
    );
  }

  List<Widget> _resourceCards(BuildContext context, _HomeColors colors) {
    final strings = GidaLocalizations.of(context);
    final wellness = colors.isDark
        ? (const Color(0xFF1C365F), const Color(0xFF87BAFF))
        : (const Color(0xFFE4EFFD), const Color(0xFF2359B9));
    final safety = colors.isDark
        ? (const Color(0xFF493C32), const Color(0xFFFFBE55))
        : (const Color(0xFFFFEAC5), const Color(0xFF955000));
    final support = colors.isDark
        ? (const Color(0xFF134741), const Color(0xFF68DEC1))
        : (const Color(0xFFD8F7E9), const Color(0xFF08795F));

    return [
      _HomeCard(
        colors: colors,
        title: strings.healthyScreenHabits,
        description: strings.healthyScreenHabitsDescription,
        category: strings.wellnessCategory,
        icon: Icons.self_improvement,
        badgeColor: wellness.$1,
        iconColor: wellness.$2,
        badgeRadius: 13,
        trailing: Icons.open_in_new_rounded,
        onTap: () => _openExampleLink(context),
      ),
      const SizedBox(height: 8),
      _HomeCard(
        colors: colors,
        title: strings.handlingOnlineDrama,
        description: strings.handlingOnlineDramaDescription,
        category: strings.safetyCategory,
        icon: Icons.chat_outlined,
        badgeColor: safety.$1,
        iconColor: safety.$2,
        badgeRadius: 13,
        trailing: Icons.open_in_new_rounded,
        onTap: () => _openExampleLink(context),
      ),
      const SizedBox(height: 8),
      _HomeCard(
        colors: colors,
        title: strings.someoneToTalkTo,
        description: strings.someoneToTalkToDescription,
        category: strings.supportCategory,
        icon: Icons.support_agent,
        badgeColor: support.$1,
        iconColor: support.$2,
        badgeRadius: 13,
        trailing: Icons.open_in_new_rounded,
        onTap: () => _openExampleLink(context),
      ),
    ];
  }

  Future<void> _showResources(BuildContext context, _HomeColors colors) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? gidaOnboardingNavy : const Color(0xFFF3F6FA),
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
              ..._resourceCards(sheetContext, colors),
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

class _UsagePreview extends StatelessWidget {
  const _UsagePreview({required this.runtime, required this.colors});

  final GidaRuntime runtime;
  final _HomeColors colors;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final captionStyle = textTheme.bodySmall?.copyWith(
      color: colors.secondary,
      fontSize: 11,
    );

    if (!runtime.usageAccessEnabled || runtime.hasUsageError) {
      return Text(
        runtime.hasUsageError
            ? strings.usageReadError
            : strings.turnOnUsageToView,
        style: captionStyle,
      );
    }

    final limits = {
      for (final app in runtime.dailyLimits ?? const [])
        if (app.dailyLimit > Duration.zero) app.packageName: app.dailyLimit,
    };
    final usage = runtime.todayUsage;
    final showProgress = limits.isNotEmpty && usage != null;
    final totalLabel = formatGidaDuration(strings, runtime.todayTotal);

    if (!showProgress) {
      return Text(
        strings.todayUsageLabel(totalLabel),
        style: textTheme.titleLarge?.copyWith(color: colors.foreground),
      );
    }

    final limitTotal = limits.values.fold(
      Duration.zero,
      (sum, limit) => sum + limit,
    );
    final limitedUsage = usage
        .where((app) => limits.containsKey(app.packageName))
        .fold(Duration.zero, (sum, app) => sum + app.duration);
    final progress = (limitedUsage.inMilliseconds / limitTotal.inMilliseconds)
        .clamp(0.0, 1.0);
    final limitCaption = strings.limitedUsageLabel(
      formatGidaDuration(strings, limitedUsage),
      formatGidaDuration(strings, limitTotal),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: strings.todayUsageLabel(totalLabel),
          excludeSemantics: true,
          child: Text(
            totalLabel,
            style: textTheme.headlineMedium?.copyWith(
              color: colors.foreground,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: progress,
          minHeight: 4,
          borderRadius: BorderRadius.circular(99),
          color: colors.progress,
          backgroundColor: colors.track,
          stopIndicatorRadius: 0,
          trackGap: 0,
          semanticsLabel: strings.limitedApps,
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 2,
            children: [
              Text(limitCaption, style: captionStyle),
              Text(
                strings.limitedApps,
                style: captionStyle?.copyWith(color: colors.accent),
              ),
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
    required this.title,
    required this.icon,
    required this.badgeColor,
    this.description,
    this.detail,
    this.iconColor,
    this.badgeSize = 41,
    this.badgeRadius,
    this.verticalPadding = 8,
    this.gradient,
    this.outline,
    this.category,
    this.footer,
    this.trailing,
    this.outlinedTrailing = false,
    this.onTap,
  });

  final _HomeColors colors;
  final String title;
  final String? description;
  final Widget? detail;
  final IconData icon;
  final Color badgeColor;
  final Color? iconColor;
  final double badgeSize;
  final double? badgeRadius;
  final double verticalPadding;
  final Gradient? gradient;
  final Color? outline;
  final String? category;
  final String? footer;
  final IconData? trailing;
  final bool outlinedTrailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(15));
    final textTheme = Theme.of(context).textTheme;
    final border = outline ?? (colors.isDark ? colors.outline : null);
    final actionIcon = trailing;
    final badgeForeground = iconColor ?? colors.icon;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: colors.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x14162949),
                  blurRadius: 16,
                  offset: Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: colors.card,
            gradient: gradient,
            borderRadius: radius,
            border: border == null ? null : Border.all(color: border),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 13,
                vertical: verticalPadding,
              ),
              child: Row(
                children: [
                  GidaIconBadge(
                    icon: icon,
                    background: badgeColor,
                    foreground: badgeForeground,
                    size: badgeSize,
                    iconSize: badgeSize > 41 ? 24 : 22,
                    radius: badgeRadius,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (category case final label?) ...[
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(99),
                              border: colors.isDark
                                  ? Border.all(
                                      color: badgeForeground.withValues(
                                        alpha: 0.32,
                                      ),
                                    )
                                  : null,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                label,
                                style: textTheme.labelSmall?.copyWith(
                                  color: badgeForeground,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                        ],
                        Text(
                          title,
                          style: textTheme.titleMedium?.copyWith(
                            color: colors.foreground,
                            height: 1.24,
                            fontSize: gradient == null ? 15 : 16,
                          ),
                        ),
                        const SizedBox(height: 3),
                        ?detail,
                        if (description case final label?)
                          Text(
                            label,
                            style: textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: colors.secondary,
                            ),
                          ),
                        if (footer case final label?) ...[
                          const SizedBox(height: 5),
                          Text(
                            label,
                            style: textTheme.labelLarge?.copyWith(
                              color: colors.foreground,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (actionIcon != null) ...[
                    const SizedBox(width: 8),
                    if (outlinedTrailing)
                      Container(
                        alignment: Alignment.center,
                        width: 29,
                        height: 29,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.outline),
                        ),
                        child: Icon(
                          actionIcon,
                          size: 21,
                          color: colors.secondary,
                        ),
                      )
                    else
                      Icon(actionIcon, size: 19, color: colors.secondary),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeColors {
  const _HomeColors(this.isDark);

  final bool isDark;

  Color get foreground => isDark ? Colors.white : gidaOnboardingNavy;
  Color get secondary =>
      isDark ? const Color(0xFFABBDD5) : const Color(0xFF536580);
  Color get icon => isDark ? gidaOnboardingTeal : gidaOnboardingNavy;
  Color get accent =>
      isDark ? const Color(0xFF70DFCF) : const Color(0xFF007A6A);
  Color get progress =>
      isDark ? const Color(0xFF27CDA1) : const Color(0xFF0CAA86);
  Color get track => isDark ? const Color(0xFF3A4E66) : const Color(0xFFE2EAF0);
  Color get card => isDark ? const Color(0xDB192D49) : Colors.white;
  Color get outline =>
      isDark ? const Color(0x756687AC) : const Color(0xFFD5DCE5);
  Color get protectionBadge =>
      isDark ? const Color(0xFF1AB96B) : const Color(0xFF168A4C);
  Color get protectionOutline =>
      isDark ? const Color(0xFF176346) : const Color(0xFFAAE5BA);
  Color get warningBadge =>
      isDark ? const Color(0xFFB04443) : const Color(0xFFAB3639);
  Color get warningOutline =>
      isDark ? const Color(0xFFFF9F98) : const Color(0xFFE8A2A2);
  Gradient get protectionGradient => LinearGradient(
    colors: isDark
        ? const [Color(0xFF123E3B), Color(0xFF10372F)]
        : const [Color(0xFFDFFBE9), Color(0xFFE8FAEC)],
  );
  Gradient get warningGradient => LinearGradient(
    colors: isDark
        ? const [Color(0xFF492936), Color(0xFF382D42)]
        : const [Color(0xFFFFE9E6), Color(0xFFFFF4F0)],
  );
}
