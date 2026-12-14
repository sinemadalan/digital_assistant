import 'package:flutter/material.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../widgets/gida_widgets.dart';

class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({
    required this.runtime,
    required this.onContinue,
    required this.onSkip,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onContinue;
  final VoidCallback onSkip;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(GidaStrings.permissionSettingsError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: GidaColors.background,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: AnimatedBuilder(
            animation: runtime,
            builder: (context, _) {
              final missing =
                  (runtime.accessibilityEnabled ? 0 : 1) +
                  (runtime.usageAccessEnabled ? 0 : 1);
              final continueLabel = missing == 0
                  ? GidaStrings.continueLabel
                  : GidaStrings.requiredPermissionsLeft(missing);
              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      children: [
                        Text(
                          GidaStrings.brand,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const Divider(
                          height: 18,
                          color: GidaColors.outlineVariant,
                        ),
                        Text(
                          GidaStrings.permissions,
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          GidaStrings.permissionsIntro,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 18),
                        _PermissionCard(
                          title: GidaStrings.accessibilityService,
                          description: GidaStrings.accessibilityDescription,
                          icon: Icons.visibility_outlined,
                          required: true,
                          granted: runtime.accessibilityEnabled,
                          actionLabel: runtime.accessibilityEnabled
                              ? GidaStrings.accessOn
                              : GidaStrings.turnOnAccess,
                          onPressed: () =>
                              _run(context, runtime.openAccessibilitySettings),
                        ),
                        const SizedBox(height: 14),
                        _PermissionCard(
                          title: GidaStrings.usageAccess,
                          description: GidaStrings.usageDescription,
                          icon: Icons.hourglass_bottom,
                          required: true,
                          granted: runtime.usageAccessEnabled,
                          actionLabel: runtime.usageAccessEnabled
                              ? GidaStrings.accessOn
                              : GidaStrings.turnOnAccess,
                          onPressed: () =>
                              _run(context, runtime.openUsageAccessSettings),
                        ),
                        const SizedBox(height: 14),
                        _PermissionCard(
                          title: GidaStrings.notifications,
                          description: GidaStrings.notificationsDescription,
                          icon: Icons.notifications_active_outlined,
                          required: false,
                          granted: runtime.notificationAllowed,
                          actionLabel: runtime.notificationAllowed
                              ? GidaStrings.alertsOn
                              : GidaStrings.allowAlerts,
                          onPressed: runtime.notificationAllowed
                              ? null
                              : () => _run(
                                  context,
                                  runtime.requestNotificationPermission,
                                ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                    child: Column(
                      children: [
                        TextButton.icon(
                          onPressed: onSkip,
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.arrow_forward, size: 16),
                          label: const Text(GidaStrings.skip),
                          style: TextButton.styleFrom(
                            foregroundColor: GidaColors.onSurface,
                            textStyle: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: FilledButton(
                            onPressed: missing == 0 ? onContinue : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: GidaColors.primary,
                              foregroundColor: GidaColors.white,
                              disabledBackgroundColor: GidaColors.surfaceHigh,
                              disabledForegroundColor: GidaColors
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.7),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(continueLabel),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.required,
    required this.granted,
    required this.actionLabel,
    required this.onPressed,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool required;
  final bool granted;
  final String actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final recommended = !required;
    return GidaSurfaceCard(
      padding: const EdgeInsets.all(14),
      color: GidaColors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GidaIconBadge(
                icon: icon,
                background: recommended
                    ? GidaColors.tertiaryContainer
                    : GidaColors.surfaceLow,
                foreground: GidaColors.primary,
                size: 36,
                iconSize: 20,
                radius: 12,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 1),
                    Text(
                      granted
                          ? GidaStrings.enabled
                          : (required
                                ? GidaStrings.required
                                : GidaStrings.recommended),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: granted
                            ? GidaColors.secondary
                            : required
                            ? GidaColors.error
                            : GidaColors.tertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                backgroundColor: recommended
                    ? GidaColors.white
                    : GidaColors.primary,
                foregroundColor: recommended
                    ? GidaColors.onSurface
                    : GidaColors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}
