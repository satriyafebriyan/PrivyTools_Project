import 'dart:typed_data';

import 'ocr_recognizer.dart';

OcrRecognizerClient createPlatformOcrRecognizer() =>
    const StubOcrRecognizerClient();

class StubOcrRecognizerClient implements OcrRecognizerClient {
  const StubOcrRecognizerClient();

  @override
  Future<RawOcrOutput> recognizeText(Uint8List imageBytes) async {
    throw const OcrUnavailableException(
      'Pengenalan teks offline (Google ML Kit OCR) hanya tersedia di perangkat Android.',
    );
  }
}
