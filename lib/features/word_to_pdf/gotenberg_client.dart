import 'dart:typed_data';

import 'gotenberg_client_stub.dart'
    if (dart.library.io) 'gotenberg_client_io.dart'
    if (dart.library.js_interop) 'gotenberg_client_web.dart';

class GotenbergException implements Exception {
  const GotenbergException(
    this.message, {
    this.isConfigurationError = false,
  });

  final String message;
  final bool isConfigurationError;

  @override
  String toString() => message;
}

/// Platform-independent client for Gotenberg (LibreOffice) DOCX -> PDF conversion.
abstract class GotenbergClient {
  factory GotenbergClient.platform() => createPlatformGotenbergClient();

  /// Converts [docxBytes] to PDF via a Gotenberg endpoint or PrivyTools Proxy.
  ///
  /// When [useProxyRoute] is true, sends to `<baseUrl>/convert/gotenberg`
  /// using form field `file`. Otherwise sends directly to
  /// `<baseUrl>/forms/libreoffice/convert` using Gotenberg's `files` field.
  Future<Uint8List> convertDocxToPdf({
    required Uint8List docxBytes,
    required String fileName,
    required String baseUrl,
    bool useProxyRoute = false,
    String? proxyAppKey,
    String? deviceId,
    bool Function()? isCancelled,
  });
}
