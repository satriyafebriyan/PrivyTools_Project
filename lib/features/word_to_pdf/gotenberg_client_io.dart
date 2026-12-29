import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'gotenberg_client.dart';

GotenbergClient createPlatformGotenbergClient() => const IoGotenbergClient();

/// Android/IO multipart HTTP implementation for Gotenberg LibreOffice PDF conversion.
class IoGotenbergClient implements GotenbergClient {
  const IoGotenbergClient();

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
    var cleanedBase = baseUrl.trim();
    while (cleanedBase.endsWith('/')) {
      cleanedBase = cleanedBase.substring(0, cleanedBase.length - 1);
    }

    final parsedBase = Uri.tryParse(cleanedBase);
    if (cleanedBase.isEmpty ||
        parsedBase == null ||
        !(parsedBase.scheme == 'https' || parsedBase.scheme == 'http') ||
        parsedBase.host.isEmpty) {
      throw const GotenbergException(
        'Layanan Standar HD (Gotenberg) sedang belum aktif saat ini. Silakan gunakan Ultra HD (ConvertAPI) atau Mode Lokal (Offline).',
        isConfigurationError: true,
      );
    }

    final Uri endpoint;
    final String fieldName;
    if (useProxyRoute || cleanedBase.endsWith('/convert/gotenberg')) {
      endpoint = cleanedBase.endsWith('/convert/gotenberg')
          ? Uri.parse(cleanedBase)
          : Uri.parse('$cleanedBase/convert/gotenberg');
      fieldName = 'file';
    } else if (cleanedBase.endsWith('/forms/libreoffice/convert')) {
      endpoint = Uri.parse(cleanedBase);
      fieldName = 'files';
    } else {
      endpoint = Uri.parse('$cleanedBase/forms/libreoffice/convert');
      fieldName = 'files';
    }

    // 45s connection timeout tolerates Free Tier cold starts (e.g. Render sleep wake-up).
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 45);
    try {
      final boundary =
          '----PrivyToolsGotenberg${DateTime.now().microsecondsSinceEpoch}';
      final request = await client.postUrl(endpoint);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      if (proxyAppKey != null && proxyAppKey.trim().isNotEmpty) {
        request.headers.set('X-PrivyTools-App-Key', proxyAppKey.trim());
      }
      if (deviceId != null && deviceId.trim().isNotEmpty) {
        request.headers.set('X-Device-Id', deviceId.trim());
      }

      var safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      if (safeName.isEmpty) {
        safeName = 'document.docx';
      } else if (!safeName.toLowerCase().endsWith('.docx')) {
        safeName = '$safeName.docx';
      }

      final body = BytesBuilder(copy: false)
        ..add(utf8.encode('--$boundary\r\n'))
        ..add(
          utf8.encode(
            'Content-Disposition: form-data; name="$fieldName"; filename="$safeName"\r\n',
          ),
        )
        ..add(
          utf8.encode(
            'Content-Type: application/vnd.openxmlformats-officedocument.wordprocessingml.document\r\n\r\n',
          ),
        )
        ..add(docxBytes)
        ..add(utf8.encode('\r\n--$boundary--\r\n'));

      final payload = body.takeBytes();
      request.contentLength = payload.length;
      request.add(payload);

      if (isCancelled?.call() ?? false) {
        request.abort();
        throw const GotenbergException('Konversi dibatalkan.');
      }

      final response =
          await request.close().timeout(const Duration(seconds: 90));
      final chunks = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 90))) {
        if (isCancelled?.call() ?? false) {
          throw const GotenbergException('Konversi dibatalkan.');
        }
        chunks.add(chunk);
      }

      final responseBytes = chunks.takeBytes();
      if (response.statusCode == 200) {
        if (responseBytes.length >= 5 &&
            utf8.decode(responseBytes.sublist(0, 5), allowMalformed: true) ==
                '%PDF-') {
          return responseBytes;
        }
        throw const GotenbergException(
          'Server Gotenberg mengembalikan respons bukan PDF yang valid.',
        );
      }

      final detail = _extractErrorMessage(responseBytes);
      switch (response.statusCode) {
        case 401:
        case 403:
          throw GotenbergException(
            'Akses ke server Gotenberg ditolak ($detail).',
          );
        case 413:
          throw const GotenbergException(
            'Ukuran dokumen terlalu besar untuk server Gotenberg.',
          );
        case 429:
          throw GotenbergException(
            'Server Gotenberg sedang sibuk, coba lagi sebentar ($detail).',
          );
        case 400:
        case 422:
          throw GotenbergException(
            'Dokumen DOCX ditolak atau rusak ($detail).',
          );
        default:
          throw GotenbergException(
            'Gagal mengonversi via Gotenberg (HTTP ${response.statusCode}): $detail',
          );
      }
    } on GotenbergException {
      rethrow;
    } on SocketException {
      throw const GotenbergException(
        'Tidak dapat terhubung ke server Gotenberg. Cek koneksi internet/URL server atau gunakan Mode Lokal (Offline).',
      );
    } on TimeoutException {
      throw const GotenbergException(
        'Koneksi ke server Gotenberg timeout. Coba lagi atau gunakan Mode Lokal.',
      );
    } on HttpException catch (error) {
      throw GotenbergException(
        'Gangguan jaringan saat menghubungi Gotenberg: ${error.message}',
      );
    } on HandshakeException catch (error) {
      throw GotenbergException(
        'Koneksi aman (TLS) ke server Gotenberg gagal: ${error.message}',
      );
    } finally {
      client.close(force: true);
    }
  }

  String _extractErrorMessage(Uint8List bytes) {
    final text = utf8.decode(bytes, allowMalformed: true).trim();
    if (text.isEmpty) return 'error tidak diketahui';
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        final msg = decoded['message'] ?? decoded['error'] ?? decoded['Message'];
        if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      }
    } catch (_) {
      // Plain text error body from Gotenberg.
    }
    return text.length > 160 ? '${text.substring(0, 160)}...' : text;
  }
}
