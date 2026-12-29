import 'dart:typed_data';

import 'bg_cloud_client_stub.dart'
    if (dart.library.io) 'bg_cloud_client_io.dart'
    if (dart.library.js_interop) 'bg_cloud_client_web.dart';

class CloudBgRemovalException implements Exception {
  const CloudBgRemovalException(this.message, {this.isQuotaOrAuth = false});

  final String message;
  final bool isQuotaOrAuth;

  @override
  String toString() => message;
}

/// Platform-independent multipart HTTP client for optional remove.bg API calls.
abstract class BgCloudClient {
  factory BgCloudClient.platform() => createPlatformBgCloudClient();

  Future<Uint8List> removeBackground({
    required Uint8List imageBytes,
    required String fileName,
    required String apiKey,
    bool Function()? isCancelled,
  });
}
