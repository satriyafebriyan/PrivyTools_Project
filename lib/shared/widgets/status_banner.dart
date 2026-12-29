import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

enum StatusBannerTone { info, warning, error, success }

/// Reusable status banner for loading notes, warnings, errors, and confirmations.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.tone,
    required this.message,
    this.title,
    this.action,
  });

  final StatusBannerTone tone;
  final String message;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final (IconData icon, Color accent, Color background) = switch (tone) {
      StatusBannerTone.info => (
        Icons.info_outline_rounded,
        palette.primary,
        palette.primaryContainer.withValues(alpha: 0.45),
      ),
      StatusBannerTone.warning => (
        Icons.warning_amber_rounded,
        const Color(0xFFF59E0B),
        const Color(0x22F59E0B),
      ),
      StatusBannerTone.error => (
        Icons.error_outline_rounded,
        colorScheme.error,
        colorScheme.error.withValues(alpha: 0.12),
      ),
      StatusBannerTone.success => (
        Icons.check_circle_outline_rounded,
        palette.secondary,
        palette.secondaryContainer.withValues(alpha: 0.55),
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null) ...[
                      Text(
                        title!,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                    ],
                    Text(
                      message,
                      style: textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            action!,
          ],
        ],
      ),
    );
  }
}
