import 'dart:io';

import 'package:flutter/services.dart';

import 'android_html_pdf_renderer.dart';

HtmlToPdfRenderer createPlatformHtmlToPdfRenderer() =>
    const IoAndroidHtmlToPdfRenderer();

class IoAndroidHtmlToPdfRenderer implements HtmlToPdfRenderer {
  const IoAndroidHtmlToPdfRenderer();

  static const MethodChannel _channel = MethodChannel('privytools/html_to_pdf');

  @override
  Future<Uint8List?> renderHtmlToPdf({
    required String html,
    required double pageWidthPt,
    required double pageHeightPt,
  }) async {
    if (!Platform.isAndroid) {
      return null;
    }

    try {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'renderHtmlToPdf',
        <String, dynamic>{
          'html': html,
          'pageWidthPt': pageWidthPt,
          'pageHeightPt': pageHeightPt,
        },
      );
      if (bytes != null && bytes.length >= 5) {
        return bytes;
      }
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
