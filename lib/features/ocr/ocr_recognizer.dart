import 'dart:typed_data';

import 'ocr_recognizer_stub.dart'
    if (dart.library.io) 'ocr_recognizer_io.dart';

class OcrUnavailableException implements Exception {
  const OcrUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RawOcrOutput {
  const RawOcrOutput({
    required this.text,
    required this.blockCount,
    required this.lineCount,
  });

  final String text;
  final int blockCount;
  final int lineCount;
}

/// Platform-independent interface for offline OCR text recognition.
abstract class OcrRecognizerClient {
  factory OcrRecognizerClient.platform() => createPlatformOcrRecognizer();

  Future<RawOcrOutput> recognizeText(Uint8List imageBytes);
}
