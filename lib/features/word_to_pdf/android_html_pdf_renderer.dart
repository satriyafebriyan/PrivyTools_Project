import 'dart:typed_data';

import 'android_html_pdf_renderer_stub.dart'
    if (dart.library.io) 'android_html_pdf_renderer_io.dart';

/// Platform bridge that renders self-contained HTML5 + CSS into a multi-page
/// PDF using Android's built-in WebView + PdfDocument (100% offline).
abstract class HtmlToPdfRenderer {
  factory HtmlToPdfRenderer.platform() => createPlatformHtmlToPdfRenderer();

  Future<Uint8List?> renderHtmlToPdf({
    required String html,
    required double pageWidthPt,
    required double pageHeightPt,
  });
}
