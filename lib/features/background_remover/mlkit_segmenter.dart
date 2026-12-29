import 'dart:typed_data';

import 'mlkit_segmenter_stub.dart'
    if (dart.library.io) 'mlkit_segmenter_io.dart'
    if (dart.library.js_interop) 'mlkit_segmenter_web.dart';

class MlKitUnavailableException implements Exception {
  const MlKitUnavailableException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Platform-independent interface for Google ML Kit Selfie Segmentation.
abstract class MlKitSegmenterClient {
  factory MlKitSegmenterClient.platform() => createPlatformMlKitSegmenter();

  /// Returns a transparent RGBA PNG cutout for human/selfie subjects.
  Future<Uint8List> segmentPerson(Uint8List imageBytes);
}
