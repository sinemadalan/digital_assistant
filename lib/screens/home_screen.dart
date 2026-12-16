import 'package:flutter/material.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.runtime,
    required this.onOpenProfile,
    required this.onOpenUsage,
    required this.onOpenPermissions,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenUsage;
  final VoidCallback onOpenPermissions;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return ListView(
      key: const PageStorageKey('gida-home'),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      children: [
        GidaPageHeader(title: GidaStrings.brand, onProfile: onOpenProfile),
        const SizedBox(height: 14),
        _ProtectionCard(
          active: runtime.hasRequiredPermissions,
          onOpenPermissions: onOpenPermissions,
        ),
        const SizedBox(height: 20),
        GidaSectionHeading(title: strings.activity),
        const SizedBox(height: 8),
        _ActivityCard(runtime: runtime, onTap: onOpenUsage),
        const SizedBox(height: 20),
        GidaSectionHeading(
          title: strings.helpfulResources,
          trailing: Text(
            strings.externalGuides,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
        const SizedBox(height: 8),
        _ResourceCard(
          title: strings.healthyScreenHabits,
          description: strings.healthyScreenHabitsDescription,
          icon: Icons.self_improvement,
          background: GidaColors.tertiaryContainer,
          foreground: GidaColors.onTertiaryContainer,
          onTap: () => _openExampleLink(context),
        ),
        const SizedBox(height: 8),
        _ResourceCard(
          title: strings.handlingOnlineDrama,
          description: strings.handlingOnlineDramaDescription,
          icon: Icons.chat_outlined,
          background: GidaColors.peach,
          foreground: GidaColors.primary,
          onTap: () => _openExampleLink(context),
        ),
        const SizedBox(height: 8),
        _ResourceCard(
          title: strings.someoneToTalkTo,
          description: strings.someoneToTalkToDescription,
          icon: Icons.support_agent,
          background: GidaColors.secondaryContainer,
          foreground: GidaColors.onSecondaryContainer,
          onTap: () => _openExampleLink(context),
        ),
      ],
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
    required this.active,
    required this.onOpenPermissions,
  });

  final bool active;
  final VoidCallback onOpenPermissions;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return Material(
      color: active ? GidaColors.secondaryContainer : GidaColors.errorContainer,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: active ? null : onOpenPermissions,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GidaIconBadge(
                icon: active ? Icons.verified_user : Icons.gpp_bad,
                background: active ? GidaColors.secondary : GidaColors.error,
                foreground: GidaColors.white,
                size: 42,
                iconSize: 21,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      active
                          ? strings.permissionsActive
                          : strings.permissionsOff,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: active
                            ? GidaColors.onSecondaryContainer
                            : GidaColors.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      active
                          ? strings.permissionsActiveDescription
                          : strings.permissionsOffDescription,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: active
                            ? GidaColors.onSecondaryContainer
                            : GidaColors.onErrorContainer,
                      ),
                    ),
                    if (!active) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${strings.goToPermissions}  →',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: GidaColors.onErrorContainer,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.runtime, required this.onTap});

  final GidaRuntime runtime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return Material(
      color: GidaColors.white,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: GidaSurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const GidaIconBadge(
                icon: Icons.bar_chart,
                background: GidaColors.peach,
                foreground: GidaColors.primary,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.appUsageAndLimits,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      runtime.usageAccessEnabled
                          ? strings.todayUsageLabel(
                              formatGidaDuration(strings, runtime.todayTotal),
                            )
                          : strings.turnOnUsageToView,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: GidaColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: GidaColors.white,
    borderRadius: BorderRadius.circular(24),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: GidaSurfaceCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            GidaIconBadge(
              icon: icon,
              background: background,
              foreground: foreground,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.open_in_new,
              size: 19,
              color: GidaColors.onSurface,
            ),
          ],
        ),
      ),
    ),
  );
}
