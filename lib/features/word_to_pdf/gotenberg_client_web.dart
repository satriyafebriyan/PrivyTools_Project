import 'dart:typed_data';

import 'gotenberg_client.dart';

GotenbergClient createPlatformGotenbergClient() => const WebGotenbergClient();

/// Web stub explaining browser CORS requirements for Gotenberg conversion.
class WebGotenbergClient implements GotenbergClient {
  const WebGotenbergClient();

  @override
  Future<Uint8List> convertDocxToPdf({
    required Uint8List docxBytes,
    required String fileName,
    required String baseUrl,
    bool useProxyRoute = false,
    String? proxyAppKey,
    String? deviceId,
    bool Function()? isCancelled,
  }) async {
    throw const GotenbergException(
      'Konversi Gotenberg langsung dari browser Web belum diaktifkan. Gunakan aplikasi Android untuk mode Standar HD (Gotenberg) atau gunakan Mode Lokal di Web.',
    );
  }
}
