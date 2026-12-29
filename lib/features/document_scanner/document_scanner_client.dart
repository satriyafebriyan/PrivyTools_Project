import 'dart:typed_data';

import 'document_scanner_client_stub.dart'
    if (dart.library.io) 'document_scanner_client_io.dart';

class DocumentScannerUnavailableException implements Exception {
  const DocumentScannerUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DocumentScanCancelledException implements Exception {
  const DocumentScanCancelledException();

  @override
  String toString() => 'Pemindaian dokumen dibatalkan.';
}

class NativeScanPayload {
  const NativeScanPayload({
    this.pdfBytes,
    required this.pageImageBytes,
    required this.pageCount,
  });

  final Uint8List? pdfBytes;
  final List<Uint8List> pageImageBytes;
  final int pageCount;
}

/// Platform-independent interface for Google ML Kit Document Scanner.
abstract class NativeDocumentScannerClient {
  factory NativeDocumentScannerClient.platform() =>
      createPlatformDocumentScannerClient();

  Future<NativeScanPayload> scanDocument({int pageLimit = 10});
}
