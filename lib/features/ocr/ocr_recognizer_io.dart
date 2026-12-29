import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

import 'ocr_recognizer.dart';

OcrRecognizerClient createPlatformOcrRecognizer() =>
    const IoMlKitOcrRecognizerClient();

/// Android offline implementation using `google_mlkit_text_recognition`.
class IoMlKitOcrRecognizerClient implements OcrRecognizerClient {
  const IoMlKitOcrRecognizerClient();

  @override
  Future<RawOcrOutput> recognizeText(Uint8List imageBytes) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw const OcrUnavailableException(
        'Pengenalan teks offline (Google ML Kit OCR) hanya berjalan di perangkat Android/iOS.',
      );
    }

    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw const FormatException('Gambar tidak valid atau rusak.');
    }

    final oriented = img.bakeOrientation(decoded);
    final tempDir = await Directory.systemTemp.createTemp('privytools_ocr_');
    final tempFile = File('${tempDir.path}${Platform.pathSeparator}ocr.png');
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      await tempFile.writeAsBytes(img.encodePng(oriented), flush: true);
      final inputImage = InputImage.fromFilePath(tempFile.path);
      final recognized = await recognizer.processImage(inputImage);

      int lineCount = 0;
      for (final block in recognized.blocks) {
        lineCount += block.lines.length;
      }

      return RawOcrOutput(
        text: recognized.text.trim(),
        blockCount: recognized.blocks.length,
        lineCount: lineCount,
      );
    } finally {
      await recognizer.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }
}
