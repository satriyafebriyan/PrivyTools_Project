import 'dart:convert';
import 'dart:typed_data';

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';
import 'ocr_recognizer.dart';

export 'ocr_recognizer.dart' show OcrUnavailableException;

class OcrExtractionResult {
  const OcrExtractionResult({
    required this.text,
    required this.blockCount,
    required this.lineCount,
    required this.wordCount,
    required this.charCount,
    required this.sourceName,
  });

  final String text;
  final int blockCount;
  final int lineCount;
  final int wordCount;
  final int charCount;
  final String sourceName;

  bool get isEmpty => text.trim().isEmpty;
}

/// Offline OCR service extracting text from images and exporting `.txt` files.
class OcrService {
  OcrService({
    required this._fileService,
    OcrRecognizerClient? recognizerClient,
  }) : _recognizer = recognizerClient ?? OcrRecognizerClient.platform();

  final LocalFileService _fileService;
  final OcrRecognizerClient _recognizer;

  Future<OcrExtractionResult> extractText(PickedImageData source) async {
    if (source.bytes.isEmpty) {
      throw const FormatException('Gambar yang dipilih kosong.');
    }

    final raw = await _recognizer.recognizeText(source.bytes);
    final cleaned = raw.text.trim();
    final words = cleaned.isEmpty
        ? 0
        : cleaned.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

    return OcrExtractionResult(
      text: cleaned,
      blockCount: raw.blockCount,
      lineCount: raw.lineCount,
      wordCount: words,
      charCount: cleaned.length,
      sourceName: source.name,
    );
  }

  Future<SavedOutputFile> saveTextFile({
    required String text,
    required String sourceName,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Teks kosong, tidak ada yang disimpan.');
    }
    final bytes = Uint8List.fromList(utf8.encode(trimmed));
    final fileName = buildOutputFileName(
      originalName: sourceName,
      suffix: 'ocr',
      extension: 'txt',
    );
    return _fileService.saveOutput(
      subfolder: 'OCR',
      fileName: fileName,
      bytes: bytes,
      mimeType: 'text/plain',
    );
  }
}
