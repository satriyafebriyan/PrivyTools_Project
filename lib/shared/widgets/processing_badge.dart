import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/tool_item.dart';

/// Displays an honest indicator of how a feature processes files.
class ProcessingBadge extends StatelessWidget {
  const ProcessingBadge({
    super.key,
    required this.mode,
    required this.label,
  });

  final ProcessingMode mode;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isLocal = mode == ProcessingMode.local;
    final bgColor = isLocal ? palette.localBadgeBg : palette.cloudBadgeBg;
    final fgColor = isLocal ? palette.localBadgeFg : palette.cloudBadgeFg;
    final icon = isLocal ? Icons.shield_outlined : Icons.cloud_sync_outlined;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fgColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: fgColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
