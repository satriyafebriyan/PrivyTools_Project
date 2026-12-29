import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shared Open / Share / Save Copy (or Download on Web) action buttons.
class OutputActionsBar extends StatelessWidget {
  const OutputActionsBar({
    super.key,
    required this.onOpen,
    required this.onShare,
    required this.onSaveCopy,
    this.isBusy = false,
  });

  final VoidCallback onOpen;
  final VoidCallback onShare;
  final VoidCallback onSaveCopy;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          onPressed: isBusy ? null : onOpen,
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('Open'),
        ),
        FilledButton.tonalIcon(
          onPressed: isBusy ? null : onShare,
          icon: const Icon(Icons.share_rounded, size: 18),
          label: const Text('Share'),
        ),
        OutlinedButton.icon(
          onPressed: isBusy ? null : onSaveCopy,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(kIsWeb ? 'Download' : 'Save Copy'),
        ),
      ],
    );
  }
}
