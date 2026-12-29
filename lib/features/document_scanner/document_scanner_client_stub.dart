import 'document_scanner_client.dart';

NativeDocumentScannerClient createPlatformDocumentScannerClient() =>
    const StubDocumentScannerClient();

class StubDocumentScannerClient implements NativeDocumentScannerClient {
  const StubDocumentScannerClient();

  @override
  Future<NativeScanPayload> scanDocument({int pageLimit = 10}) async {
    throw const DocumentScannerUnavailableException(
      'Pemindai kamera otomatis (Google ML Kit Document Scanner) hanya tersedia di Android. Gunakan opsi "Scan & Filter dari Galeri".',
    );
  }
}
