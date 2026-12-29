import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'bg_cloud_client.dart';

BgCloudClient createPlatformBgCloudClient() => const IoBgCloudClient();

/// Android/IO multipart HTTP implementation for Slazzer API v2.0.
class IoBgCloudClient implements BgCloudClient {
  const IoBgCloudClient();

  static final Uri _endpoint = Uri.parse(
    'https://api.slazzer.com/v2.0/remove_image_background',
  );

  @override
  Future<Uint8List> removeBackground({
    required Uint8List imageBytes,
    required String fileName,
    required String apiKey,
    bool Function()? isCancelled,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const CloudBgRemovalException(
        'API key Slazzer belum diisi.',
        isQuotaOrAuth: true,
      );
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final boundary =
          '----PrivyToolsBoundary${DateTime.now().microsecondsSinceEpoch}';
      final request = await client.postUrl(_endpoint);
      request.headers.set('API-KEY', trimmedKey);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );

      final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final body = BytesBuilder(copy: false)
        ..add(utf8.encode('--$boundary\r\n'))
        ..add(
          utf8.encode(
            'Content-Disposition: form-data; name="source_image_file"; filename="$safeName"\r\n',
          ),
        )
        ..add(utf8.encode('Content-Type: application/octet-stream\r\n\r\n'))
        ..add(imageBytes)
        ..add(utf8.encode('\r\n--$boundary--\r\n'));

      final payload = body.takeBytes();
      request.contentLength = payload.length;
      request.add(payload);

      if (isCancelled?.call() ?? false) {
        request.abort();
        throw const CloudBgRemovalException('Proses dibatalkan.');
      }

      final response =
          await request.close().timeout(const Duration(seconds: 45));
      final chunks = <int>[];
      await for (final chunk in response) {
        if (isCancelled?.call() ?? false) {
          throw const CloudBgRemovalException('Proses dibatalkan.');
        }
        chunks.addAll(chunk);
      }

      final responseBytes = Uint8List.fromList(chunks);
      if (response.statusCode == 200) {
        if (responseBytes.isEmpty) {
          throw const CloudBgRemovalException(
            'Layanan Slazzer mengembalikan hasil kosong.',
          );
        }
        return responseBytes;
      }

      final errorDetail = _extractApiError(responseBytes);
      switch (response.statusCode) {
        case 401:
        case 403:
          throw CloudBgRemovalException(
            'API key Slazzer tidak valid atau ditolak ($errorDetail).',
            isQuotaOrAuth: true,
          );
        case 402:
        case 429:
          throw CloudBgRemovalException(
            'Kuota Slazzer habis atau batas permintaan tercapai ($errorDetail).',
            isQuotaOrAuth: true,
          );
        case 400:
          throw CloudBgRemovalException(
            'Gambar tidak didukung oleh Slazzer ($errorDetail).',
          );
        default:
          throw CloudBgRemovalException(
            'Gagal memproses via Slazzer (HTTP ${response.statusCode}): $errorDetail',
          );
      }
    } on SocketException {
      throw const CloudBgRemovalException(
        'Tidak ada koneksi internet. Gunakan Mode Lokal (ML Kit / Latar Polos).',
      );
    } on TimeoutException {
      throw const CloudBgRemovalException(
        'Koneksi ke Slazzer timeout. Coba lagi atau gunakan Mode Lokal.',
      );
    } finally {
      client.close(force: true);
    }
  }

  String _extractApiError(Uint8List bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) {
        final msg = decoded['error'] ?? decoded['message'];
        if (msg is String && msg.isNotEmpty) return msg;
      }
    } catch (_) {
      // Ignore malformed JSON error body.
    }
    return 'error tidak diketahui';
  }
}
