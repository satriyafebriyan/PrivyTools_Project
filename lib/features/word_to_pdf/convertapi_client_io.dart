import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'convertapi_client.dart';

ConvertApiClient createPlatformConvertApiClient() => const IoConvertApiClient();

/// Android/IO multipart HTTP implementation for ConvertAPI v2 (`docx` -> `pdf`)
/// and optional PrivyTools Proxy mode.
class IoConvertApiClient implements ConvertApiClient {
  const IoConvertApiClient();

  static final Uri _directEndpoint = Uri.parse(
    'https://v2.convertapi.com/convert/docx/to/pdf',
  );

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
    var cleanedProxy = (proxyBaseUrl ?? '').trim();
    while (cleanedProxy.endsWith('/')) {
      cleanedProxy = cleanedProxy.substring(0, cleanedProxy.length - 1);
    }
    final useProxy = cleanedProxy.isNotEmpty;

    final token = apiToken.trim();
    if (!useProxy && token.isEmpty) {
      throw const ConvertApiException(
        'API token ConvertAPI belum dikonfigurasi. Isi API Token pribadi Anda di Pengaturan atau konfigurasi server proxy.',
        isAuthOrQuota: true,
      );
    }

    final Uri endpoint;
    if (useProxy) {
      final parsed = Uri.tryParse(cleanedProxy);
      if (parsed == null ||
          !(parsed.scheme == 'https' || parsed.scheme == 'http') ||
          parsed.host.isEmpty) {
        throw const ConvertApiException(
          'URL server proxy ConvertAPI tidak valid.',
        );
      }
      endpoint = cleanedProxy.endsWith('/convert/convertapi')
          ? Uri.parse(cleanedProxy)
          : Uri.parse('$cleanedProxy/convert/convertapi');
    } else {
      endpoint = _directEndpoint;
    }

    // 45s connection timeout tolerates Free Tier proxy cold starts.
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 45);
    try {
      final boundary =
          '----PrivyToolsDocx${DateTime.now().microsecondsSinceEpoch}';
      final request = await client.postUrl(endpoint);
      if (useProxy) {
        if (proxyAppKey != null && proxyAppKey.trim().isNotEmpty) {
          request.headers.set('X-PrivyTools-App-Key', proxyAppKey.trim());
        }
        if (deviceId != null && deviceId.trim().isNotEmpty) {
          request.headers.set('X-Device-Id', deviceId.trim());
        }
      } else {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );

      var safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      if (safeName.isEmpty) {
        safeName = 'document.docx';
      } else if (!safeName.toLowerCase().endsWith('.docx')) {
        safeName = '$safeName.docx';
      }

      final body = BytesBuilder(copy: false);
      if (!useProxy) {
        body
          ..add(utf8.encode('--$boundary\r\n'))
          ..add(
            utf8.encode(
              'Content-Disposition: form-data; name="StoreFile"\r\n\r\nfalse\r\n',
            ),
          );
      }
      final fileFieldName = useProxy ? 'file' : 'File';
      body
        ..add(utf8.encode('--$boundary\r\n'))
        ..add(
          utf8.encode(
            'Content-Disposition: form-data; name="$fileFieldName"; filename="$safeName"\r\n',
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
        throw const ConvertApiException('Konversi dibatalkan.');
      }

      final response =
          await request.close().timeout(const Duration(seconds: 90));
      final chunks = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 90))) {
        if (isCancelled?.call() ?? false) {
          throw const ConvertApiException('Konversi dibatalkan.');
        }
        chunks.add(chunk);
      }

      final responseBytes = chunks.takeBytes();
      if (response.statusCode == 200) {
        if (useProxy) {
          final reportedUsed =
              int.tryParse(response.headers.value('x-quota-used') ?? '');
          if (reportedUsed != null && reportedUsed > 0) {
            onServerQuotaUsed?.call(reportedUsed);
          }
          if (responseBytes.length >= 5 &&
              utf8.decode(responseBytes.sublist(0, 5), allowMalformed: true) ==
                  '%PDF-') {
            return responseBytes;
          }
          throw const ConvertApiException(
            'Server proxy tidak mengembalikan data PDF yang valid.',
          );
        }

        final dynamic decoded;
        try {
          decoded = jsonDecode(utf8.decode(responseBytes));
        } on FormatException {
          throw const ConvertApiException(
            'Respons ConvertAPI tidak valid (bukan JSON).',
          );
        }
        if (decoded is Map &&
            decoded['Files'] is List &&
            (decoded['Files'] as List).isNotEmpty) {
          final firstFile = (decoded['Files'] as List).first;
          if (firstFile is Map && firstFile['FileData'] is String) {
            final pdfBytes = base64Decode(firstFile['FileData'] as String);
            if (pdfBytes.length >= 5 &&
                utf8.decode(pdfBytes.sublist(0, 5), allowMalformed: true) ==
                    '%PDF-') {
              return pdfBytes;
            }
          }
        }
        throw const ConvertApiException(
          'Respons ConvertAPI tidak berisi data PDF yang valid.',
        );
      }

      final detail = _extractErrorMessage(responseBytes);
      final isDailyLimitHeader =
          response.headers.value('x-quota-exhausted')?.toLowerCase() == 'true';

      switch (response.statusCode) {
        case 401:
        case 403:
          throw ConvertApiException(
            useProxy
                ? 'Akses ke server proxy ditolak ($detail).'
                : 'API token ConvertAPI tidak valid atau ditolak ($detail).',
            isAuthOrQuota: true,
          );
        case 402:
        case 429:
        case 5000:
          throw ConvertApiException(
            isDailyLimitHeader
                ? 'Batas harian ConvertAPI default telah tercapai di server ($detail).'
                : 'Kuota/kredit ConvertAPI habis atau batas tercapai ($detail).',
            isAuthOrQuota: true,
            isDailyLimitReached: isDailyLimitHeader,
          );
        case 413:
          throw const ConvertApiException(
            'Ukuran dokumen melebihi batas maksimal untuk ConvertAPI.',
          );
        case 400:
        case 422:
          throw ConvertApiException(
            'Dokumen DOCX ditolak atau rusak ($detail).',
          );
        default:
          throw ConvertApiException(
            'Gagal mengonversi via ConvertAPI (HTTP ${response.statusCode}): $detail',
          );
      }
    } on ConvertApiException {
      rethrow;
    } on SocketException {
      throw const ConvertApiException(
        'Tidak ada koneksi internet. Gunakan Mode Lokal (Offline) atau cek jaringan Anda.',
      );
    } on TimeoutException {
      throw const ConvertApiException(
        'Koneksi ke ConvertAPI timeout. Coba lagi atau gunakan Mode Gotenberg / Lokal.',
      );
    } on HttpException catch (error) {
      throw ConvertApiException(
        'Terjadi gangguan jaringan saat menghubungi ConvertAPI: ${error.message}',
      );
    } on HandshakeException catch (error) {
      throw ConvertApiException(
        'Koneksi aman (TLS) ke ConvertAPI gagal: ${error.message}',
      );
    } finally {
      client.close(force: true);
    }
  }

  String _extractErrorMessage(Uint8List bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) {
        final msg = decoded['Message'] ?? decoded['message'] ?? decoded['error'];
        if (msg is String && msg.isNotEmpty) return msg;
      }
    } catch (_) {
      // Ignore non-JSON error body.
    }
    return 'error tidak diketahui';
  }
}
