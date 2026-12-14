import 'package:flutter/material.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../widgets/gida_widgets.dart';

class ProfileSheet extends StatelessWidget {
  const ProfileSheet({
    required this.runtime,
    required this.onRevoke,
    super.key,
  });

  final GidaRuntime runtime;
  final Future<void> Function() onRevoke;

  Future<void> _confirmRevoke(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: GidaColors.background,
        title: const Text(GidaStrings.confirmRevokeTitle),
        content: const Text(GidaStrings.confirmRevokeDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(GidaStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: GidaColors.error,
              foregroundColor: GidaColors.white,
            ),
            child: const Text(GidaStrings.revokeAccess),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await onRevoke();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(GidaStrings.profileRevokeError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    return Container(
      height: screenHeight * 0.9,
      decoration: const BoxDecoration(
        color: GidaColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: GidaColors.outlineVariant,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          GidaStrings.profile,
                          style: Theme.of(context).textTheme.displayMedium,
                        ),
                      ),
                      Material(
                        color: GidaColors.peach,
                        shape: const CircleBorder(),
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(false),
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(Icons.close, size: 19),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _SectionLabel(GidaStrings.deviceInfo),
                  const SizedBox(height: 6),
                  GidaSurfaceCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const GidaIconBadge(
                          icon: Icons.phone_android,
                          background: GidaColors.peach,
                          foreground: GidaColors.primary,
                          size: 42,
                          radius: 12,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                runtime.deviceName ??
                                    GidaStrings.unknownPhoneName,
                                style: Theme.of(context).textTheme.titleMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                GidaStrings.devicePlatform,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const GidaStatusPill(
                          label: GidaStrings.active,
                          background: GidaColors.secondaryContainer,
                          foreground: GidaColors.onSecondaryContainer,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const _SectionLabel(GidaStrings.pairedParent),
                  const SizedBox(height: 6),
                  GidaSurfaceCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const GidaIconBadge(
                          icon: Icons.supervisor_account,
                          background: GidaColors.secondaryContainer,
                          foreground: GidaColors.secondary,
                          size: 42,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                GidaStrings.placeholderParentName,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                GidaStrings.placeholderParentDescription,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const GidaStatusPill(
                          label: GidaStrings.placeholderStatus,
                          background: GidaColors.peach,
                          foreground: GidaColors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          GidaStrings.linkedTeachers,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: GidaColors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      Text(
                        GidaStrings.linkedCount,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GidaSurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        _TeacherRow(
                          name: GidaStrings.placeholderTeacherOne,
                          details: GidaStrings.placeholderTeacherOneDescription,
                        ),
                        const Divider(height: 1, color: Color(0x55DEC0B6)),
                        _TeacherRow(
                          name: GidaStrings.placeholderTeacherTwo,
                          details: GidaStrings.placeholderTeacherTwoDescription,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton.icon(
                  onPressed: () => _confirmRevoke(context),
                  icon: const Icon(Icons.link_off, size: 17),
                  label: const Text(GidaStrings.revokeAccess),
                  style: FilledButton.styleFrom(
                    backgroundColor: GidaColors.error,
                    foregroundColor: GidaColors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: GidaColors.onSurfaceVariant,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _TeacherRow extends StatelessWidget {
  const _TeacherRow({required this.name, required this.details});

  final String name;
  final String details;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        const GidaIconBadge(
          icon: Icons.school_outlined,
          background: GidaColors.tertiaryContainer,
          foreground: GidaColors.primary,
          size: 38,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: Theme.of(context).textTheme.titleMedium),
              Text(details, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        Text(
          GidaStrings.placeholderStatus,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: GidaColors.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
