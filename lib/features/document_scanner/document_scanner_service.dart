import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';
import 'document_scanner_client.dart';

export 'document_scanner_client.dart'
    show DocumentScanCancelledException, DocumentScannerUnavailableException;

enum DocumentScanFilter { original, enhanced, blackAndWhite }

extension DocumentScanFilterX on DocumentScanFilter {
  String get label {
    switch (this) {
      case DocumentScanFilter.original:
        return 'Asli';
      case DocumentScanFilter.enhanced:
        return 'Dokumen Tajam';
      case DocumentScanFilter.blackAndWhite:
        return 'Hitam Putih (B&W)';
    }
  }
}

class DocumentScanResult {
  const DocumentScanResult({
    required this.outputFile,
    required this.pageCount,
    required this.previewImages,
    this.usedNativeScanner = false,
  });

  final SavedOutputFile outputFile;
  final int pageCount;
  final List<Uint8List> previewImages;
  final bool usedNativeScanner;

  String get fileName => outputFile.fileName;
  int get sizeBytes => outputFile.sizeBytes;
  Uint8List get outputBytes => outputFile.bytes;
}

/// Offline Document Scanner service combining:
/// 1) Google ML Kit Document Scanner on Android (auto edge crop, perspective, B&W, PDF)
/// 2) Local gallery enhancement filters (Sharp Document / B&W Scan) + PDF export
class DocumentScannerService {
  DocumentScannerService({
    required this._fileService,
    NativeDocumentScannerClient? nativeScanner,
  }) : _nativeScanner = nativeScanner ?? NativeDocumentScannerClient.platform();

  final LocalFileService _fileService;
  final NativeDocumentScannerClient _nativeScanner;

  Future<DocumentScanResult> scanWithNativeCamera({
    String? customFileName,
    int pageLimit = 10,
  }) async {
    final payload = await _nativeScanner.scanDocument(pageLimit: pageLimit);

    final Uint8List pdfBytes;
    if (payload.pdfBytes != null && payload.pdfBytes!.length >= 5) {
      pdfBytes = payload.pdfBytes!;
    } else if (payload.pageImageBytes.isNotEmpty) {
      pdfBytes = await _buildPdfFromImages(payload.pageImageBytes);
    } else {
      throw const DocumentScanCancelledException();
    }

    final baseName =
        (customFileName != null && customFileName.trim().isNotEmpty)
            ? sanitizeFileNameStem(customFileName.trim(), fallback: 'scan_doc')
            : 'scan_dokumen';
    final fileName = buildOutputFileName(
      originalName: baseName,
      suffix: 'scan',
      extension: 'pdf',
    );
    final saved = await _fileService.saveOutput(
      subfolder: 'ScannedPDF',
      fileName: fileName,
      bytes: pdfBytes,
      mimeType: 'application/pdf',
    );

    return DocumentScanResult(
      outputFile: saved,
      pageCount: payload.pageCount,
      previewImages: payload.pageImageBytes,
      usedNativeScanner: true,
    );
  }

  /// Applies a clean document enhancement filter (Original, High-Contrast Color,
  /// or Crisp Black & White Scan) offline to a photo.
  Uint8List applyFilter(Uint8List rawBytes, DocumentScanFilter filter) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Gambar dokumen rusak atau tidak didukung.');
    }
    final oriented = img.bakeOrientation(decoded);

    if (filter == DocumentScanFilter.original) {
      return Uint8List.fromList(img.encodeJpg(oriented, quality: 90));
    }

    if (filter == DocumentScanFilter.enhanced) {
      final adjusted = img.adjustColor(
        oriented,
        contrast: 1.28,
        brightness: 1.06,
        saturation: 1.05,
      );
      return Uint8List.fromList(img.encodeJpg(adjusted, quality: 90));
    }

    // Crisp Black & White document scan filter (grayscale + strong contrast + clean paper white)
    final gray = img.grayscale(oriented);
    final boosted = img.adjustColor(gray, contrast: 1.75, brightness: 1.12);
    for (int y = 0; y < boosted.height; y++) {
      for (int x = 0; x < boosted.width; x++) {
        final px = boosted.getPixel(x, y);
        final lum = px.r.toInt();
        final v = lum > 188 ? 255 : (lum < 72 ? 20 : lum);
        px.r = v;
        px.g = v;
        px.b = v;
      }
    }
    return Uint8List.fromList(img.encodeJpg(boosted, quality: 88));
  }

  Future<DocumentScanResult> exportGalleryPagesToPdf({
    required List<PickedImageData> pages,
    required DocumentScanFilter filter,
    String? customFileName,
  }) async {
    if (pages.isEmpty) {
      throw const FormatException('Pilih minimal 1 foto dokumen.');
    }

    final processed = <Uint8List>[];
    for (final page in pages) {
      processed.add(applyFilter(page.bytes, filter));
    }

    final pdfBytes = await _buildPdfFromImages(processed);
    final baseName =
        (customFileName != null && customFileName.trim().isNotEmpty)
            ? sanitizeFileNameStem(customFileName.trim(), fallback: 'scan_doc')
            : sanitizeFileNameStem(pages.first.name, fallback: 'scan_dokumen');
    final fileName = buildOutputFileName(
      originalName: baseName,
      suffix: 'scan',
      extension: 'pdf',
    );
    final saved = await _fileService.saveOutput(
      subfolder: 'ScannedPDF',
      fileName: fileName,
      bytes: pdfBytes,
      mimeType: 'application/pdf',
    );

    return DocumentScanResult(
      outputFile: saved,
      pageCount: processed.length,
      previewImages: processed,
      usedNativeScanner: false,
    );
  }

  Future<Uint8List> _buildPdfFromImages(List<Uint8List> pageImages) async {
    final doc = pw.Document(
      creator: 'PrivyTools',
      producer: 'PrivyTools Offline Document Scanner',
    );

    for (final bytes in pageImages) {
      final pdfImg = pw.MemoryImage(bytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(18),
          build: (_) => pw.Center(
            child: pw.Image(pdfImg, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }

    return doc.save();
  }
}
