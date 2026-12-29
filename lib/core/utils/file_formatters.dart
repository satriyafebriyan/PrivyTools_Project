import 'dart:math' as math;

/// Supported image extensions for Phase 2 local tools.
const List<String> kSupportedImageExtensions = ['jpg', 'jpeg', 'png', 'webp'];

/// Supported Word document extensions for Phase 3 Word to PDF.
const List<String> kSupportedDocxExtensions = ['docx'];

/// Formats a byte count into a human-readable string.
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  double value = bytes / 1024;
  int unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 2)} ${units[unitIndex]}';
}

/// Returns the lowercase extension without leading dot, or empty string.
String extensionOf(String pathOrName) {
  final dotIndex = pathOrName.lastIndexOf('.');
  if (dotIndex < 0 || dotIndex == pathOrName.length - 1) return '';
  return pathOrName.substring(dotIndex + 1).toLowerCase();
}

/// Returns the MIME type for a supported image extension.
String imageMimeTypeForExtension(String extension) {
  switch (extension.toLowerCase()) {
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    default:
      return 'image/jpeg';
  }
}

/// Checks whether [pathOrName] has a supported image extension.
bool isSupportedImageExtension(String pathOrName) {
  return kSupportedImageExtensions.contains(extensionOf(pathOrName));
}

/// Returns the base name without extension, sanitized for safe filenames.
String sanitizeFileNameStem(String fileName, {String fallback = 'privytools'}) {
  final slashSplit = fileName.split(RegExp(r'[/\\]'));
  final leaf = slashSplit.isNotEmpty ? slashSplit.last : fileName;
  final dotIndex = leaf.lastIndexOf('.');
  final rawStem = dotIndex > 0 ? leaf.substring(0, dotIndex) : leaf;
  final cleaned = rawStem
      .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (cleaned.isEmpty) return fallback;
  return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
}

/// Builds a unique output filename with a compact timestamp suffix.
String buildOutputFileName({
  required String originalName,
  required String suffix,
  required String extension,
  DateTime? now,
}) {
  final stem = sanitizeFileNameStem(originalName);
  final timestamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final ext = extension.startsWith('.') ? extension.substring(1) : extension;
  return '${stem}_${suffix}_$timestamp.$ext';
}

/// Computes human-readable savings summary between original and output sizes.
String formatCompressionDelta(int originalBytes, int outputBytes) {
  if (originalBytes <= 0) return '0%';
  final diff = originalBytes - outputBytes;
  final pct = (diff.abs() / originalBytes) * 100;
  final clampedPct = math.min(pct, 999.9).toStringAsFixed(1);
  if (diff > 0) {
    return 'Saved $clampedPct% (${formatBytes(diff)})';
  }
  if (diff == 0) {
    return 'Same size as original';
  }
  return 'Larger by $clampedPct% (+${formatBytes(-diff)})';
}
