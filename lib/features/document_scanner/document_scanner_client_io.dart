import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';

import 'document_scanner_client.dart';

NativeDocumentScannerClient createPlatformDocumentScannerClient() =>
    const IoMlKitDocumentScannerClient();

/// Android implementation using Google ML Kit Document Scanner (auto-crop,
/// perspective correction, filters, and direct PDF + JPEG output).
class IoMlKitDocumentScannerClient implements NativeDocumentScannerClient {
  const IoMlKitDocumentScannerClient();

  @override
  Future<NativeScanPayload> scanDocument({int pageLimit = 10}) async {
    if (!Platform.isAndroid) {
      throw const DocumentScannerUnavailableException(
        'Pemindai kamera otomatis (Google ML Kit Document Scanner) hanya berjalan di perangkat Android. Gunakan opsi "Scan & Filter dari Galeri".',
      );
    }

    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: const {DocumentFormat.pdf, DocumentFormat.jpeg},
        pageLimit: pageLimit.clamp(1, 20),
        mode: ScannerMode.full,
        isGalleryImport: true,
      ),
    );

    try {
      final result = await scanner.scanDocument();
      Uint8List? pdfBytes;
      int pageCount = 0;

      final pdfRes = result.pdf;
      if (pdfRes != null && pdfRes.uri.isNotEmpty) {
        final pdfFile = _fileFromUriOrPath(pdfRes.uri);
        if (await pdfFile.exists()) {
          pdfBytes = await pdfFile.readAsBytes();
          pageCount = pdfRes.pageCount;
        }
      }

      final pageImages = <Uint8List>[];
      for (final rawImgUri in result.images ?? const <String>[]) {
        if (rawImgUri.isEmpty) continue;
        final imgFile = _fileFromUriOrPath(rawImgUri);
        if (await imgFile.exists()) {
          pageImages.add(await imgFile.readAsBytes());
        }
      }

      if (pdfBytes == null && pageImages.isEmpty) {
        throw const DocumentScanCancelledException();
      }

      return NativeScanPayload(
        pdfBytes: pdfBytes,
        pageImageBytes: pageImages,
        pageCount: pageCount > 0 ? pageCount : pageImages.length,
      );
    } on PlatformException catch (error) {
      final msg = (error.message ?? '').toLowerCase();
      if (msg.contains('cancel')) {
        throw const DocumentScanCancelledException();
      }
      throw DocumentScannerUnavailableException(
        'Pemindai dokumen tidak dapat dijalankan (${error.message ?? error.code}). Anda tetap dapat menggunakan "Scan & Filter dari Galeri".',
      );
    } finally {
      await scanner.close();
    }
  }

  File _fileFromUriOrPath(String uriOrPath) {
    if (uriOrPath.startsWith('file://')) {
      return File.fromUri(Uri.parse(uriOrPath));
    }
    return File(uriOrPath);
  }
}
