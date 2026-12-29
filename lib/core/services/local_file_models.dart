import 'dart:typed_data';

/// Represents a validated image file selected by the user.
class PickedImageData {
  const PickedImageData({
    required this.name,
    required this.bytes,
    required this.extension,
    required this.sizeBytes,
    this.width,
    this.height,
  });

  final String name;
  final Uint8List bytes;
  final String extension;
  final int sizeBytes;
  final int? width;
  final int? height;

  String get formatLabel => extension.toUpperCase();

  String get resolutionLabel =>
      width != null && height != null ? '$width × $height px' : 'Unknown';
}

/// Represents a validated DOCX document selected by the user.
class PickedDocxData {
  const PickedDocxData({
    required this.name,
    required this.bytes,
    required this.sizeBytes,
  });

  final String name;
  final Uint8List bytes;
  final int sizeBytes;

  String get formatLabel => 'DOCX';
}

/// Platform-agnostic representation of a generated output file.
///
/// On Android/IO, [localPath] holds the saved filesystem path.
/// On Web, [localPath] is `null` and [bytes] is used for preview, opening,
/// sharing, or downloading.
class SavedOutputFile {
  const SavedOutputFile({
    required this.fileName,
    required this.bytes,
    required this.mimeType,
    required this.locationLabel,
    this.localPath,
  });

  final String fileName;
  final Uint8List bytes;
  final String mimeType;
  final String locationLabel;
  final String? localPath;

  int get sizeBytes => bytes.length;
  bool get hasLocalPath => localPath != null && localPath!.isNotEmpty;
}

/// Outcome returned when attempting to open a generated output file.
enum FileOpenStatus { success, noAppFound, permissionDenied, error }

class FileOpenOutcome {
  const FileOpenOutcome(this.status, [this.message]);

  final FileOpenStatus status;
  final String? message;
}

/// Result of picking one or more images, separating valid files from skipped ones.
class ImagePickBatchResult {
  const ImagePickBatchResult({
    required this.picked,
    required this.skippedNames,
    required this.wasCancelled,
  });

  final List<PickedImageData> picked;
  final List<String> skippedNames;
  final bool wasCancelled;
}
