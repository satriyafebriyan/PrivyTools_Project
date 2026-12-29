import 'dart:typed_data';

import 'convertapi_client.dart';

ConvertApiClient createPlatformConvertApiClient() =>
    const WebConvertApiClient();

/// Web stub explaining browser CORS limits for direct ConvertAPI calls.
class WebConvertApiClient implements ConvertApiClient {
  const WebConvertApiClient();

  @override
  Future<Uint8List> convertDocxToPdf({
    required Uint8List docxBytes,
    required String fileName,
    required String apiToken,
    String? proxyBaseUrl,
    String? proxyAppKey,
    String? deviceId,
    void Function(int used)? onServerQuotaUsed,
    bool Function()? isCancelled,
  }) async {
    throw const ConvertApiException(
      'Pemanggilan langsung ConvertAPI dari browser Web dibatasi CORS. Gunakan Mode Lokal di Web atau jalankan di Android.',
    );
  }
}
