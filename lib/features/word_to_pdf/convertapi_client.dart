import 'dart:typed_data';

import 'convertapi_client_stub.dart'
    if (dart.library.io) 'convertapi_client_io.dart'
    if (dart.library.js_interop) 'convertapi_client_web.dart';

class ConvertApiException implements Exception {
  const ConvertApiException(
    this.message, {
    this.isAuthOrQuota = false,
    this.isDailyLimitReached = false,
  });

  final String message;
  final bool isAuthOrQuota;
  final bool isDailyLimitReached;

  @override
  String toString() => message;
}

/// Platform-independent client for ConvertAPI DOCX -> PDF conversion.
/// Supports direct ConvertAPI calls (personal user token or local dev token)
/// and secure Proxy mode (where the owner's secret token stays on the server).
abstract class ConvertApiClient {
  factory ConvertApiClient.platform() => createPlatformConvertApiClient();

  Future<Uint8List> convertDocxToPdf({
    required Uint8List docxBytes,
    required String fileName,
    required String apiToken,
    String? proxyBaseUrl,
    String? proxyAppKey,
    String? deviceId,
    void Function(int used)? onServerQuotaUsed,
    bool Function()? isCancelled,
  });
}
