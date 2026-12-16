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
      fontWeight: FontWeight.w800,
    );
    final protectionActive = runtime.hasRequiredPermissions;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: ListView(
          key: const PageStorageKey('gida-home'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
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
              iconColor: protectionActive && isDark
                  ? gidaOnboardingNavy
                  : Colors.white,
              gradient: protectionActive
                  ? colors.protectionGradient
                  : colors.warningGradient,
              outline: protectionActive
                  ? colors.protectionOutline
                  : colors.warningOutline,
              descriptionColor: protectionActive && isDark
                  ? const Color(0xFF96DFC6)
                  : colors.secondary,
              footer: protectionActive ? null : strings.goToPermissions,
              onTap: protectionActive ? null : onOpenPermissions,
            ),
            const SizedBox(height: 19),
            Semantics(
              header: true,
              child: Text(strings.activity, style: sectionStyle),
            ),
            const SizedBox(height: 9),
            _HomeCard(
              colors: colors,
              title: strings.appUsageAndLimits,
              description: runtime.usageAccessEnabled
                  ? strings.todayUsageLabel(
                      formatGidaDuration(strings, runtime.todayTotal),
                    )
                  : strings.turnOnUsageToView,
              icon: Icons.bar_chart,
              badgeColor: colors.badgeColor(const Color(0xFFDDF4F5)),
              trailing: Icons.chevron_right_rounded,
              onTap: onOpenUsage,
            ),
            const SizedBox(height: 19),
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
                Text(
                  strings.externalGuides,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            _HomeCard(
              colors: colors,
              title: strings.healthyScreenHabits,
              description: strings.healthyScreenHabitsDescription,
              icon: Icons.self_improvement,
              badgeColor: colors.badgeColor(const Color(0xFFDAEDFA)),
              trailing: Icons.open_in_new,
              onTap: () => _openExampleLink(context),
            ),
            const SizedBox(height: 8),
            _HomeCard(
              colors: colors,
              title: strings.handlingOnlineDrama,
              description: strings.handlingOnlineDramaDescription,
              icon: Icons.chat_outlined,
              badgeColor: colors.badgeColor(const Color(0xFFDDF4F5)),
              trailing: Icons.open_in_new,
              onTap: () => _openExampleLink(context),
            ),
            const SizedBox(height: 8),
            _HomeCard(
              colors: colors,
              title: strings.someoneToTalkTo,
              description: strings.someoneToTalkToDescription,
              icon: Icons.support_agent,
              badgeColor: colors.badgeColor(const Color(0xFFD9F6E4)),
              trailing: Icons.open_in_new,
              onTap: () => _openExampleLink(context),
            ),
          ],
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

class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.colors,
    required this.title,
    required this.description,
    required this.icon,
    required this.badgeColor,
    this.iconColor,
    this.gradient,
    this.outline,
    this.descriptionColor,
    this.footer,
    this.trailing,
    this.onTap,
  });

  final _HomeColors colors;
  final String title;
  final String description;
  final IconData icon;
  final Color badgeColor;
  final Color? iconColor;
  final Gradient? gradient;
  final Color? outline;
  final Color? descriptionColor;
  final String? footer;
  final IconData? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(18));
    final textTheme = Theme.of(context).textTheme;
    final border = outline ?? (colors.isDark ? colors.outline : null);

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
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Row(
                children: [
                  GidaIconBadge(
                    icon: icon,
                    background: badgeColor,
                    foreground: iconColor ?? colors.icon,
                    size: 42,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: textTheme.titleMedium?.copyWith(
                            color: colors.foreground,
                            height: 1.24,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: descriptionColor ?? colors.secondary,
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
                  if (trailing case final actionIcon?) ...[
                    const SizedBox(width: 8),
                    Icon(actionIcon, size: 20, color: colors.secondary),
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
  Color get card => isDark ? const Color(0xD6192F4D) : Colors.white;
  Color get outline =>
      isDark ? const Color(0x756687AC) : const Color(0xFFD5DCE5);
  Color badgeColor(Color light) => isDark ? const Color(0xFF175251) : light;
  Color get protectionBadge =>
      isDark ? const Color(0xFF28D56E) : const Color(0xFF138542);
  Color get protectionOutline =>
      isDark ? const Color(0xFF27CC63) : const Color(0xFF8ADDA7);
  Color get warningBadge =>
      isDark ? const Color(0xFFB04443) : const Color(0xFFAB3639);
  Color get warningOutline =>
      isDark ? const Color(0xFFFF9F98) : const Color(0xFFE8A2A2);
  Gradient get protectionGradient => LinearGradient(
    colors: isDark
        ? const [Color(0xFF113547), Color(0xFF114B48)]
        : const [Color(0xFFE0FBEA), Color(0xFFECF9F5)],
  );
  Gradient get warningGradient => LinearGradient(
    colors: isDark
        ? const [Color(0xFF492936), Color(0xFF382D42)]
        : const [Color(0xFFFFE9E6), Color(0xFFFFF4F0)],
  );
}
