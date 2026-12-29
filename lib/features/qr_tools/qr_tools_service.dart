import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';

enum QrContentType { text, url, wifi }

extension QrContentTypeX on QrContentType {
  String get label {
    switch (this) {
      case QrContentType.text:
        return 'Teks';
      case QrContentType.url:
        return 'URL / Link';
      case QrContentType.wifi:
        return 'Wi-Fi';
    }
  }
}

enum QrWifiSecurity { wpa, wep, nopass }

extension QrWifiSecurityX on QrWifiSecurity {
  String get label {
    switch (this) {
      case QrWifiSecurity.wpa:
        return 'WPA / WPA2';
      case QrWifiSecurity.wep:
        return 'WEP';
      case QrWifiSecurity.nopass:
        return 'Tanpa Sandi';
    }
  }

  String get qrCodeValue {
    switch (this) {
      case QrWifiSecurity.wpa:
        return 'WPA';
      case QrWifiSecurity.wep:
        return 'WEP';
      case QrWifiSecurity.nopass:
        return 'nopass';
    }
  }
}

class ParsedQrPayload {
  const ParsedQrPayload({
    required this.raw,
    required this.typeLabel,
    this.wifiSsid,
    this.wifiPassword,
    this.wifiSecurity,
  });

  final String raw;
  final String typeLabel;
  final String? wifiSsid;
  final String? wifiPassword;
  final String? wifiSecurity;

  bool get isWifi => wifiSsid != null;
}

/// Offline QR Code generator (Text, URL, Wi-Fi PNG) and payload parser.
class QrToolsService {
  QrToolsService({required this._fileService});

  final LocalFileService _fileService;

  static String escapeWifiField(String value) {
    return value
        .replaceAll('\\', r'\\')
        .replaceAll(';', r'\;')
        .replaceAll(',', r'\,')
        .replaceAll(':', r'\:')
        .replaceAll('"', r'\"');
  }

  static String buildWifiPayload({
    required String ssid,
    required String password,
    required QrWifiSecurity security,
    bool hidden = false,
  }) {
    final cleanSsid = ssid.trim();
    if (cleanSsid.isEmpty) {
      throw const FormatException('Nama Wi-Fi (SSID) wajib diisi.');
    }
    final escapedSsid = escapeWifiField(cleanSsid);
    final escapedPass =
        security == QrWifiSecurity.nopass ? '' : escapeWifiField(password);
    final hiddenPart = hidden ? 'H:true;' : '';
    return 'WIFI:T:${security.qrCodeValue};S:$escapedSsid;P:$escapedPass;$hiddenPart;';
  }

  static ParsedQrPayload parsePayload(String raw) {
    final trimmed = raw.trim();
    if (trimmed.toUpperCase().startsWith('WIFI:')) {
      String? extract(String key) {
        final match = RegExp('$key:((?:\\\\.|[^;])*)').firstMatch(trimmed);
        if (match == null) return null;
        return match
            .group(1)!
            .replaceAll(r'\;', ';')
            .replaceAll(r'\,', ',')
            .replaceAll(r'\:', ':')
            .replaceAll(r'\"', '"')
            .replaceAll(r'\\', '\\');
      }

      return ParsedQrPayload(
        raw: trimmed,
        typeLabel: 'Jaringan Wi-Fi',
        wifiSsid: extract('S') ?? '-',
        wifiPassword: extract('P') ?? '',
        wifiSecurity: extract('T') ?? 'WPA',
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return ParsedQrPayload(raw: trimmed, typeLabel: 'URL / Tautan');
    }

    return ParsedQrPayload(raw: trimmed, typeLabel: 'Teks');
  }

  /// Renders a crisp, high-resolution QR Code PNG purely in Dart (100% offline
  /// across Android, Web, and tests without GPU shader dependencies).
  Uint8List renderQrPng({
    required String data,
    int imageSize = 768,
    Color foreground = const Color(0xFF0F172A),
    Color background = const Color(0xFFFFFFFF),
  }) {
    final trimmed = data.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Isi konten QR Code terlebih dahulu.');
    }

    final qrCode = QrCode.fromData(
      data: trimmed,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);
    final moduleCount = qrImage.moduleCount;
    const quietZone = 4;
    final totalModules = moduleCount + (quietZone * 2);
    final modulePx = (imageSize / totalModules).floor().clamp(2, 64);
    final canvasSize = modulePx * totalModules;

    final fgR = (foreground.r * 255).round().clamp(0, 255);
    final fgG = (foreground.g * 255).round().clamp(0, 255);
    final fgB = (foreground.b * 255).round().clamp(0, 255);
    final bgR = (background.r * 255).round().clamp(0, 255);
    final bgG = (background.g * 255).round().clamp(0, 255);
    final bgB = (background.b * 255).round().clamp(0, 255);

    final out = img.Image(width: canvasSize, height: canvasSize, numChannels: 4);
    img.fill(out, color: img.ColorRgba8(bgR, bgG, bgB, 255));
    final fgColor = img.ColorRgba8(fgR, fgG, fgB, 255);

    for (int row = 0; row < moduleCount; row++) {
      for (int col = 0; col < moduleCount; col++) {
        if (!qrImage.isDark(row, col)) continue;
        final x0 = (col + quietZone) * modulePx;
        final y0 = (row + quietZone) * modulePx;
        img.fillRect(
          out,
          x1: x0,
          y1: y0,
          x2: x0 + modulePx - 1,
          y2: y0 + modulePx - 1,
          color: fgColor,
        );
      }
    }

    return Uint8List.fromList(img.encodePng(out));
  }

  Future<SavedOutputFile> saveQrPng({
    required String data,
    required String stemName,
    Color foreground = const Color(0xFF0F172A),
    Color background = const Color(0xFFFFFFFF),
  }) async {
    final pngBytes = renderQrPng(
      data: data,
      foreground: foreground,
      background: background,
    );
    final fileName = buildOutputFileName(
      originalName: sanitizeFileNameStem(stemName, fallback: 'privytools_qr'),
      suffix: 'qr',
      extension: 'png',
    );
    return _fileService.saveOutput(
      subfolder: 'QRCode',
      fileName: fileName,
      bytes: pngBytes,
      mimeType: 'image/png',
    );
  }
}
