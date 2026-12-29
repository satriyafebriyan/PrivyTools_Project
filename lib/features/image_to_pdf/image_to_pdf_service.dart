import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';

enum PdfPagePreset { a4, letter, fitImage }

extension PdfPagePresetX on PdfPagePreset {
  String get label {
    switch (this) {
      case PdfPagePreset.a4:
        return 'A4';
      case PdfPagePreset.letter:
        return 'Letter';
      case PdfPagePreset.fitImage:
        return 'Fit Image';
    }
  }
}

enum PdfMarginPreset { standard, none }

extension PdfMarginPresetX on PdfMarginPreset {
  String get label {
    switch (this) {
      case PdfMarginPreset.standard:
        return 'Standard';
      case PdfMarginPreset.none:
        return 'No Margin';
    }
  }

  double get points => this == PdfMarginPreset.standard ? 24.0 : 0.0;
}

class ImageToPdfCancellationToken {
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

class ImageToPdfCancelledException implements Exception {
  const ImageToPdfCancelledException();

  @override
  String toString() => 'PDF creation was cancelled.';
}

class ImageToPdfResult {
  const ImageToPdfResult({
    required this.outputFile,
    required this.pageCount,
  });

  final SavedOutputFile outputFile;
  final int pageCount;

  Uint8List get outputBytes => outputFile.bytes;
  String get fileName => outputFile.fileName;
  int get sizeBytes => outputFile.sizeBytes;
}

/// Converts one or more local images into a single PDF document offline
/// on both Android and Flutter Web.
class ImageToPdfService {
  ImageToPdfService({required this._fileService});

  final LocalFileService _fileService;

  Future<ImageToPdfResult> createPdf({
    required List<PickedImageData> images,
    PdfPagePreset pagePreset = PdfPagePreset.a4,
    PdfMarginPreset marginPreset = PdfMarginPreset.standard,
    String? customFileName,
    ImageToPdfCancellationToken? cancellationToken,
    void Function(int current, int total, String fileName)? onProgress,
  }) async {
    if (images.isEmpty) {
      throw const FormatException('Select at least one image to create a PDF.');
    }

    void checkCancelled() {
      if (cancellationToken?.isCancelled ?? false) {
        throw const ImageToPdfCancelledException();
      }
    }

    final doc = pw.Document(
      creator: 'PrivyTools',
      producer: 'PrivyTools Local PDF Engine',
    );
    final margin = marginPreset.points;

    for (int i = 0; i < images.length; i++) {
      checkCancelled();
      final item = images[i];
      onProgress?.call(i + 1, images.length, item.name);

      final pw.MemoryImage pdfImage;
      try {
        final normalizedBytes = _normalizeImageBytesForPdf(item);
        pdfImage = pw.MemoryImage(normalizedBytes);
      } catch (error) {
        throw FormatException(
          'Could not decode "${item.name}" for PDF conversion: $error',
        );
      }

      final pageFormat = _resolvePageFormat(
        preset: pagePreset,
        image: pdfImage,
        margin: margin,
      );

      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.all(margin),
          build: (pw.Context context) {
            return pw.Center(
              child: pw.Image(
                pdfImage,
                fit: pw.BoxFit.contain,
              ),
            );
          },
        ),
      );
    }

    checkCancelled();
    final pdfBytes = await doc.save();

    checkCancelled();
    final baseName =
        (customFileName != null && customFileName.trim().isNotEmpty)
            ? sanitizeFileNameStem(
                customFileName.trim(),
                fallback: 'privytools_pdf',
              )
            : sanitizeFileNameStem(images.first.name, fallback: 'images');
    final outputFileName = buildOutputFileName(
      originalName: baseName,
      suffix: 'pdf',
      extension: 'pdf',
    );

    final savedFile = await _fileService.saveOutput(
      subfolder: 'PDF',
      fileName: outputFileName,
      bytes: pdfBytes,
      mimeType: 'application/pdf',
    );

    return ImageToPdfResult(
      outputFile: savedFile,
      pageCount: images.length,
    );
  }

  PdfPageFormat _resolvePageFormat({
    required PdfPagePreset preset,
    required pw.MemoryImage image,
    required double margin,
  }) {
    switch (preset) {
      case PdfPagePreset.a4:
        return PdfPageFormat.a4;
      case PdfPagePreset.letter:
        return PdfPageFormat.letter;
      case PdfPagePreset.fitImage:
        final imgW = (image.width ?? 595).toDouble();
        final imgH = (image.height ?? 842).toDouble();
        // Normalize width to A4 width (595 pt) while preserving exact aspect ratio.
        const targetContentWidth = 595.0;
        final ratio = imgW > 0 ? imgH / imgW : 1.414;
        final contentHeight = (targetContentWidth * ratio).clamp(120.0, 2000.0);
        return PdfPageFormat(
          targetContentWidth + (margin * 2),
          contentHeight + (margin * 2),
        );
    }
  }

  /// Ensures WebP images (and any format unsupported directly by PDF streams)
  /// are decoded, EXIF-oriented, and re-encoded to PNG/JPEG before embedding.
  Uint8List _normalizeImageBytesForPdf(PickedImageData item) {
    final ext = item.extension.toLowerCase();
    final needsConversion = ext == 'webp';
    if (!needsConversion) {
      try {
        // Fast path: verify `pdf` can read dimensions natively.
        final probe = pw.MemoryImage(item.bytes);
        if (probe.width != null && probe.height != null) {
          return item.bytes;
        }
      } catch (_) {
        // Fall through to `package:image` decode & re-encode.
      }
    }

    final decoded = img.decodeImage(item.bytes);
    if (decoded == null) {
      throw const FormatException('Unsupported or corrupted image bytes.');
    }
    final oriented = img.bakeOrientation(decoded);
    if (oriented.hasAlpha) {
      return Uint8List.fromList(img.encodePng(oriented));
    }
    return Uint8List.fromList(img.encodeJpg(oriented, quality: 92));
  }
}
