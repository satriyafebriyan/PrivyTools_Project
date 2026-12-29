import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/tool_item.dart';
import 'processing_badge.dart';

/// Reusable feature card displayed on the Home screen.
class ToolFeatureCard extends StatelessWidget {
  const ToolFeatureCard({
    super.key,
    required this.tool,
    required this.onTap,
  });

  final ToolItem tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isLocal = tool.processingMode == ProcessingMode.local;
    final accentColor = isLocal ? palette.secondary : palette.primary;
    final iconBg =
        isLocal ? palette.secondaryContainer : palette.primaryContainer;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  tool.icon,
                  color: accentColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tool.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 15,
                          color: palette.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tool.subtitle,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: 13.5,
                          ),
                    ),
                    const SizedBox(height: 12),
                    ProcessingBadge(
                      mode: tool.processingMode,
                      label: tool.processingLabel,
                    ),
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
