import 'dart:typed_data';

import 'bg_cloud_client.dart';

BgCloudClient createPlatformBgCloudClient() => const WebBgCloudClient();

/// Web stub informing users that direct browser calls to Slazzer API require a proxy
/// due to CORS, while Local Color Mode works in-browser.
class WebBgCloudClient implements BgCloudClient {
  const WebBgCloudClient();

  @override
  Future<Uint8List> removeBackground({
    required Uint8List imageBytes,
    required String fileName,
    required String apiKey,
    bool Function()? isCancelled,
  }) async {
    throw const CloudBgRemovalException(
      'Pemanggilan langsung Cloud API dibatasi CORS pada browser Web. Gunakan Mode Lokal di Web atau jalankan di Android.',
    );
  }
}
