import 'dart:typed_data';

import 'android_html_pdf_renderer.dart';

HtmlToPdfRenderer createPlatformHtmlToPdfRenderer() =>
    const StubHtmlToPdfRenderer();

class StubHtmlToPdfRenderer implements HtmlToPdfRenderer {
  const StubHtmlToPdfRenderer();

  @override
  Future<Uint8List?> renderHtmlToPdf({
    required String html,
    required double pageWidthPt,
    required double pageHeightPt,
  }) async =>
      null;
}
