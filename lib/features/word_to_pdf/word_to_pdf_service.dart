import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';
import 'android_html_pdf_renderer.dart';
import 'convertapi_client.dart';
import 'docx_html_builder.dart';
import 'gotenberg_client.dart';
import 'word_to_pdf_preferences.dart';

export 'convertapi_client.dart' show ConvertApiException;
export 'gotenberg_client.dart' show GotenbergException;

enum WordToPdfEngine { gotenberg, cloud, local }

/// Page size presets supported for local DOCX to PDF export.
enum WordPdfPagePreset { a4, letter }

extension WordPdfPagePresetX on WordPdfPagePreset {
  String get label {
    switch (this) {
      case WordPdfPagePreset.a4:
        return 'A4';
      case WordPdfPagePreset.letter:
        return 'Letter';
    }
  }

  PdfPageFormat get format {
    switch (this) {
      case WordPdfPagePreset.a4:
        return PdfPageFormat.a4;
      case WordPdfPagePreset.letter:
        return PdfPageFormat.letter;
    }
  }
}

class WordToPdfCancellationToken {
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

class WordToPdfCancelledException implements Exception {
  const WordToPdfCancelledException();

  @override
  String toString() => 'Document conversion was cancelled.';
}

/// Summary produced when validating and inspecting a DOCX archive before conversion.
class DocxInspectionSummary {
  const DocxInspectionSummary({
    required this.paragraphCount,
    required this.tableCount,
    required this.imageCount,
    required this.hasHeadersOrFooters,
    required this.hasEquationsOrCharts,
  });

  final int paragraphCount;
  final int tableCount;
  final int imageCount;
  final bool hasHeadersOrFooters;
  final bool hasEquationsOrCharts;

  bool get hasSimplifiableFeatures =>
      hasHeadersOrFooters || hasEquationsOrCharts;

  /// Heuristic indicating whether the document has complex Word elements where
  /// ConvertAPI (98-100%) is recommended over Gotenberg (90-95%).
  bool get isComplexDocument =>
      hasEquationsOrCharts ||
      (hasHeadersOrFooters && (tableCount > 0 || imageCount > 0)) ||
      tableCount >= 2;
}

/// Conversion output metadata returned by [WordToPdfService.convertToPdf].
class WordToPdfResult {
  const WordToPdfResult({
    required this.outputFile,
    required this.pageCount,
    required this.paragraphCount,
    required this.tableCount,
    required this.embeddedImageCount,
    required this.warnings,
    this.usedCloud = false,
    this.engineUsed = WordToPdfEngine.local,
    this.usedPersonalApiKey = false,
  });

  final SavedOutputFile outputFile;
  final int pageCount;
  final int paragraphCount;
  final int tableCount;
  final int embeddedImageCount;
  final List<String> warnings;
  final bool usedCloud;
  final WordToPdfEngine engineUsed;
  final bool usedPersonalApiKey;

  Uint8List get outputBytes => outputFile.bytes;
  String get fileName => outputFile.fileName;
  int get sizeBytes => outputFile.sizeBytes;
}

/// Hybrid DOCX to PDF converter supporting:
/// 1) Gotenberg Standar HD (online, unlimited, ~90-95% Word fidelity)
/// 2) ConvertAPI Ultra HD (online, ~98-100% Word fidelity, 3x/day limit on default API,
///    unlimited when user sets their own ConvertAPI token in Settings)
/// 3) Pure-Dart Local Offline engine (always available without internet).
class WordToPdfService {
  WordToPdfService({
    required this._fileService,
    ConvertApiClient? convertApiClient,
    GotenbergClient? gotenbergClient,
    WordToPdfPreferences? preferences,
    HtmlToPdfRenderer? htmlToPdfRenderer,
    this._defaultConvertApiTokenOverride,
    this._defaultGotenbergUrlOverride,
    this._defaultProxyUrlOverride,
    this._defaultProxyAppKeyOverride,
  })  : _convertApiClient = convertApiClient ?? ConvertApiClient.platform(),
        _gotenbergClient = gotenbergClient ?? GotenbergClient.platform(),
        _preferences = preferences ?? WordToPdfPreferences.instance,
        _htmlToPdfRenderer =
            htmlToPdfRenderer ?? HtmlToPdfRenderer.platform();

  /// Passed securely at build/run time via `--dart-define-from-file=env.local.json`.
  /// Never hardcode secret API tokens in source code.
  static const String defaultConvertApiToken = String.fromEnvironment(
    'CONVERTAPI_TOKEN',
    defaultValue: '',
  );

  static const String defaultGotenbergUrl = String.fromEnvironment(
    'GOTENBERG_URL',
    defaultValue: '',
  );

  static const String defaultProxyUrl = String.fromEnvironment(
    'WORD_TO_PDF_PROXY_URL',
    defaultValue: '',
  );

  static const String defaultProxyAppKey = String.fromEnvironment(
    'WORD_TO_PDF_PROXY_KEY',
    defaultValue: '',
  );

  /// Max file size (8 MB) for default ConvertAPI key to conserve shared quota.
  static const int defaultConvertApiMaxFileBytes = 8 * 1024 * 1024;

  /// Max file size (8 MB) for Gotenberg uploads (safe for 512 MB hosting plans).
  static const int gotenbergMaxFileBytes = 8 * 1024 * 1024;

  final LocalFileService _fileService;
  final ConvertApiClient _convertApiClient;
  final GotenbergClient _gotenbergClient;
  final WordToPdfPreferences _preferences;
  final HtmlToPdfRenderer _htmlToPdfRenderer;
  final String? _defaultConvertApiTokenOverride;
  final String? _defaultGotenbergUrlOverride;
  final String? _defaultProxyUrlOverride;
  final String? _defaultProxyAppKeyOverride;

  String get _effectiveDefaultConvertApiToken =>
      (_defaultConvertApiTokenOverride ?? defaultConvertApiToken).trim();

  String get _effectiveDefaultGotenbergUrl =>
      WordToPdfPreferences.normalizeServerBaseUrl(
        _defaultGotenbergUrlOverride ?? defaultGotenbergUrl,
      );

  String get _effectiveDefaultProxyUrl =>
      WordToPdfPreferences.normalizeServerBaseUrl(
        _defaultProxyUrlOverride ?? defaultProxyUrl,
      );

  String get _effectiveProxyAppKey =>
      (_defaultProxyAppKeyOverride ?? defaultProxyAppKey).trim();

  bool get hasGotenbergConfigured =>
      _effectiveDefaultGotenbergUrl.isNotEmpty ||
      (_effectiveDefaultProxyUrl.isNotEmpty &&
          !_effectiveDefaultProxyUrl.toLowerCase().contains('.workers.dev'));

  bool get hasDefaultConvertApiConfigured =>
      _effectiveDefaultProxyUrl.isNotEmpty ||
      _effectiveDefaultConvertApiToken.isNotEmpty;

  bool get hasAnyConvertApiConfigured =>
      _preferences.hasCustomConvertApiToken || hasDefaultConvertApiConfigured;

  static const double _pageMarginPoints = 48.0;

  /// Validates the DOCX container and extracts a lightweight structural summary.
  DocxInspectionSummary inspectDocx(Uint8List bytes) {
    final parsed = _parseDocxArchive(bytes);
    final body = _findFirstChildByLocalName(parsed.documentXml.rootElement, 'body');
    if (body == null) {
      throw const FormatException(
        'The DOCX document has no readable body content.',
      );
    }

    int paragraphs = 0;
    int tables = 0;
    bool hasEquationsOrCharts = false;

    for (final element in body.childElements) {
      final name = element.name.local;
      if (name == 'p') {
        paragraphs++;
      } else if (name == 'tbl') {
        tables++;
      }
    }

    for (final element in parsed.documentXml.descendants.whereType<XmlElement>()) {
      final local = element.name.local;
      if (local == 'oMath' || local == 'oMathPara' || local == 'chart') {
        hasEquationsOrCharts = true;
        break;
      }
    }

    final mediaCount = parsed.entries.keys
        .where((path) => path.startsWith('word/media/'))
        .length;
    final hasHeadersOrFooters = parsed.entries.keys.any(
      (path) =>
          (path.startsWith('word/header') || path.startsWith('word/footer')) &&
          path.endsWith('.xml'),
    );

    return DocxInspectionSummary(
      paragraphCount: paragraphs,
      tableCount: tables,
      imageCount: mediaCount,
      hasHeadersOrFooters: hasHeadersOrFooters,
      hasEquationsOrCharts: hasEquationsOrCharts,
    );
  }

  /// Converts [docx] into a PDF using either ConvertAPI Cloud HD or the
  /// local offline engine, then saves the resulting file to the device.
  Future<WordToPdfResult> convertToPdf({
    required PickedDocxData docx,
    WordToPdfEngine engine = WordToPdfEngine.local,
    WordPdfPagePreset pagePreset = WordPdfPagePreset.a4,
    String? customFileName,
    String? apiToken,
    bool cloudConsentGranted = false,
    WordToPdfCancellationToken? cancellationToken,
    void Function(String stage, double? progress)? onProgress,
  }) async {
    void checkCancelled() {
      if (cancellationToken?.isCancelled ?? false) {
        throw const WordToPdfCancelledException();
      }
    }

    if (engine == WordToPdfEngine.gotenberg) {
      checkCancelled();
      if (!cloudConsentGranted) {
        throw const FormatException(
          'Persetujuan upload wajib diberikan sebelum mengirim dokumen ke server Gotenberg.',
        );
      }

      await _preferences.load();
      if (docx.sizeBytes > gotenbergMaxFileBytes) {
        throw const FormatException(
          'Ukuran file melebihi batas 8 MB untuk konversi Gotenberg.',
        );
      }

      onProgress?.call('Validating DOCX archive...', 0.14);
      final summary = inspectDocx(docx.bytes);

      final String baseUrl;
      final bool useProxyRoute;
      if (_effectiveDefaultProxyUrl.isNotEmpty) {
        baseUrl = _effectiveDefaultProxyUrl;
        useProxyRoute = true;
      } else {
        baseUrl = _effectiveDefaultGotenbergUrl;
        useProxyRoute = false;
      }

      checkCancelled();
      onProgress?.call('Mengunggah & mengonversi via Gotenberg...', 0.45);

      final Uint8List pdfBytes;
      try {
        pdfBytes = await _gotenbergClient.convertDocxToPdf(
          docxBytes: docx.bytes,
          fileName: docx.name,
          baseUrl: baseUrl,
          useProxyRoute: useProxyRoute,
          proxyAppKey: useProxyRoute ? _effectiveProxyAppKey : null,
          deviceId: _preferences.anonymousDeviceId,
          isCancelled: () => cancellationToken?.isCancelled ?? false,
        );
      } on GotenbergException {
        checkCancelled();
        rethrow;
      }

      checkCancelled();
      onProgress?.call('Saving PDF file...', 0.90);

      final baseName =
          (customFileName != null && customFileName.trim().isNotEmpty)
              ? sanitizeFileNameStem(
                  customFileName.trim(),
                  fallback: 'privytools_doc',
                )
              : sanitizeFileNameStem(docx.name, fallback: 'document');
      final outputFileName = buildOutputFileName(
        originalName: baseName,
        suffix: 'pdf',
        extension: 'pdf',
      );

      final savedFile = await _fileService.saveOutput(
        subfolder: 'PDF',
        fileName: outputFileName,
        bytes: pdfBytes,
        mimeType: 'application/pdf',
      );

      onProgress?.call('Completed', 1.0);

      return WordToPdfResult(
        outputFile: savedFile,
        pageCount: _estimatePdfPageCount(pdfBytes),
        paragraphCount: summary.paragraphCount,
        tableCount: summary.tableCount,
        embeddedImageCount: summary.imageCount,
        warnings: const [],
        usedCloud: true,
        engineUsed: WordToPdfEngine.gotenberg,
      );
    }

    if (engine == WordToPdfEngine.cloud) {
      checkCancelled();
      if (!cloudConsentGranted) {
        throw const FormatException(
          'Persetujuan upload wajib diberikan sebelum mengirim dokumen ke ConvertAPI.',
        );
      }

      await _preferences.load();
      final explicitToken = apiToken?.trim() ?? '';
      final savedUserToken = _preferences.customConvertApiToken.trim();
      final isUsingPersonalToken =
          explicitToken.isNotEmpty || savedUserToken.isNotEmpty;

      if (!isUsingPersonalToken && _preferences.isDefaultApiDailyLimitReached) {
        throw ConvertApiException(
          'Batas harian ConvertAPI default (${_preferences.dailyDefaultLimit}x/hari) telah tercapai hari ini. Gunakan Standar HD (Gotenberg), Mode Lokal (Offline), atau pasang API Token ConvertAPI pribadi Anda di Pengaturan.',
          isAuthOrQuota: true,
          isDailyLimitReached: true,
        );
      }

      if (!isUsingPersonalToken &&
          docx.sizeBytes > defaultConvertApiMaxFileBytes) {
        throw const FormatException(
          'Ukuran file melebihi batas 8 MB untuk API ConvertAPI default. Gunakan Standar HD (Gotenberg) atau pasang API Token ConvertAPI pribadi di Pengaturan.',
        );
      }

      onProgress?.call('Validating DOCX archive...', 0.14);
      final summary = inspectDocx(docx.bytes);

      checkCancelled();
      onProgress?.call('Mengunggah & mengonversi via ConvertAPI...', 0.45);

      final String effectiveToken;
      final String? proxyUrlForCall;
      if (isUsingPersonalToken) {
        effectiveToken =
            explicitToken.isNotEmpty ? explicitToken : savedUserToken;
        proxyUrlForCall = null;
      } else if (_effectiveDefaultProxyUrl.isNotEmpty) {
        effectiveToken = '';
        proxyUrlForCall = _effectiveDefaultProxyUrl;
      } else {
        effectiveToken = _effectiveDefaultConvertApiToken;
        proxyUrlForCall = null;
      }

      int? serverReportedUsed;
      final Uint8List pdfBytes;
      try {
        pdfBytes = await _convertApiClient.convertDocxToPdf(
          docxBytes: docx.bytes,
          fileName: docx.name,
          apiToken: effectiveToken,
          proxyBaseUrl: proxyUrlForCall,
          proxyAppKey: proxyUrlForCall != null ? _effectiveProxyAppKey : null,
          deviceId: _preferences.anonymousDeviceId,
          onServerQuotaUsed: (used) => serverReportedUsed = used,
          isCancelled: () => cancellationToken?.isCancelled ?? false,
        );
      } on ConvertApiException catch (error) {
        checkCancelled();
        if (!isUsingPersonalToken && error.isDailyLimitReached) {
          await _preferences.markDefaultConvertApiExhausted();
        }
        rethrow;
      }

      checkCancelled();
      onProgress?.call('Saving PDF file...', 0.90);

      final baseName =
          (customFileName != null && customFileName.trim().isNotEmpty)
              ? sanitizeFileNameStem(
                  customFileName.trim(),
                  fallback: 'privytools_doc',
                )
              : sanitizeFileNameStem(docx.name, fallback: 'document');
      final outputFileName = buildOutputFileName(
        originalName: baseName,
        suffix: 'pdf',
        extension: 'pdf',
      );

      final savedFile = await _fileService.saveOutput(
        subfolder: 'PDF',
        fileName: outputFileName,
        bytes: pdfBytes,
        mimeType: 'application/pdf',
      );

      if (!isUsingPersonalToken) {
        await _preferences.recordDefaultConvertApiUsage(
          serverReportedUsed: serverReportedUsed,
        );
      }

      onProgress?.call('Completed', 1.0);

      return WordToPdfResult(
        outputFile: savedFile,
        pageCount: _estimatePdfPageCount(pdfBytes),
        paragraphCount: summary.paragraphCount,
        tableCount: summary.tableCount,
        embeddedImageCount: summary.imageCount,
        warnings: const [],
        usedCloud: true,
        engineUsed: WordToPdfEngine.cloud,
        usedPersonalApiKey: isUsingPersonalToken,
      );
    }

    checkCancelled();
    onProgress?.call('Validating DOCX archive...', 0.12);

    final archiveData = _parseDocxArchive(docx.bytes);
    final body = _findFirstChildByLocalName(
      archiveData.documentXml.rootElement,
      'body',
    );
    if (body == null) {
      throw const FormatException(
        'The DOCX document does not contain a readable document body.',
      );
    }

    // Prefer Android native WebView HTML+CSS -> PdfDocument rendering when
    // available so merged tables (colspan/rowspan), borders, shading, Unicode,
    // and embedded images look much cleaner offline.
    checkCancelled();
    onProgress?.call('Menyusun tata letak dokumen secara lokal...', 0.30);
    try {
      final htmlDoc = DocxHtmlBuilder.build(
        docxBytes: docx.bytes,
        fallbackPageWidthPt: pagePreset.format.width,
        fallbackPageHeightPt: pagePreset.format.height,
      );
      checkCancelled();
      onProgress?.call('Merender PDF lokal beresolusi tinggi...', 0.65);
      final webViewPdf = await _htmlToPdfRenderer.renderHtmlToPdf(
        html: htmlDoc.html,
        pageWidthPt: htmlDoc.pageWidthPt,
        pageHeightPt: htmlDoc.pageHeightPt,
      );
      checkCancelled();

      if (webViewPdf != null &&
          webViewPdf.length >= 5 &&
          utf8.decode(webViewPdf.sublist(0, 5), allowMalformed: true) ==
              '%PDF-') {
        onProgress?.call('Saving PDF file...', 0.92);
        final baseName =
            (customFileName != null && customFileName.trim().isNotEmpty)
                ? sanitizeFileNameStem(
                    customFileName.trim(),
                    fallback: 'privytools_doc',
                  )
                : sanitizeFileNameStem(docx.name, fallback: 'document');
        final outputFileName = buildOutputFileName(
          originalName: baseName,
          suffix: 'pdf',
          extension: 'pdf',
        );
        final savedFile = await _fileService.saveOutput(
          subfolder: 'PDF',
          fileName: outputFileName,
          bytes: webViewPdf,
          mimeType: 'application/pdf',
        );
        onProgress?.call('Completed', 1.0);
        return WordToPdfResult(
          outputFile: savedFile,
          pageCount: math.max(1, _estimatePdfPageCount(webViewPdf)),
          paragraphCount: htmlDoc.paragraphCount,
          tableCount: htmlDoc.tableCount,
          embeddedImageCount: htmlDoc.renderedImageCount,
          warnings: htmlDoc.warnings,
          usedCloud: false,
          engineUsed: WordToPdfEngine.local,
        );
      }
    } on WordToPdfCancelledException {
      rethrow;
    } catch (_) {
      // Gracefully fall back to pure-Dart PDF widget engine below.
    }

    checkCancelled();
    onProgress?.call('Reading styles, lists, and media...', 0.28);

    final styles = _parseStyles(archiveData.entries['word/styles.xml']);
    final numbering = _parseNumbering(archiveData.entries['word/numbering.xml']);
    final rels = _parseRelationships(
      archiveData.entries['word/_rels/document.xml.rels'],
    );

    final listCounters = <String, Map<int, int>>{};
    final warnings = <String>[];
    final bodyElements = body.childElements.toList();

    if (archiveData.entries.keys.any(
      (path) =>
          (path.startsWith('word/header') || path.startsWith('word/footer')) &&
          path.endsWith('.xml'),
    )) {
      warnings.add('Headers and footers are omitted in local conversion.');
    }

    final pageFormat = pagePreset.format;
    final maxContentWidth = pageFormat.width - (_pageMarginPoints * 2);
    final maxContentHeight = pageFormat.height - (_pageMarginPoints * 2);

    final context = _RenderContext(
      styles: styles,
      numbering: numbering,
      relationships: rels,
      entries: archiveData.entries,
      listCounters: listCounters,
      warnings: warnings,
      maxContentWidth: maxContentWidth,
      maxContentHeight: maxContentHeight,
    );

    final widgets = <pw.Widget>[];
    int paragraphCount = 0;
    int tableCount = 0;

    final totalElements = bodyElements.length;
    for (int i = 0; i < totalElements; i++) {
      checkCancelled();
      if (totalElements > 0 && (i == 0 || i % 15 == 0)) {
        final fraction = 0.32 + (0.48 * (i / totalElements));
        onProgress?.call(
          'Rendering block ${i + 1} of $totalElements...',
          fraction,
        );
      }

      final element = bodyElements[i];
      final localName = element.name.local;
      if (localName == 'p') {
        paragraphCount++;
        widgets.addAll(_buildParagraphWidgets(element, context));
      } else if (localName == 'tbl') {
        tableCount++;
        final tableWidget = _buildTableWidget(element, context);
        if (tableWidget != null) {
          widgets.add(tableWidget);
          widgets.add(pw.SizedBox(height: 8));
        }
      }
    }

    if (context.skippedMediaCount > 0) {
      warnings.add(
        '${context.skippedMediaCount} embedded media item(s) use an unsupported format (such as EMF/WMF/SVG) and were skipped.',
      );
    }
    if (context.hasEquationsOrCharts) {
      warnings.add(
        'Word equations or embedded charts are not supported by local rendering.',
      );
    }

    if (widgets.isEmpty) {
      widgets.add(
        pw.Text(
          'Empty DOCX document (no printable paragraphs, tables, or images found).',
          style: pw.TextStyle(
            fontSize: 11,
            color: PdfColors.grey700,
            fontStyle: pw.FontStyle.italic,
          ),
        ),
      );
    }

    checkCancelled();
    onProgress?.call('Building PDF document...', 0.85);

    final pdfDoc = pw.Document(
      creator: 'PrivyTools',
      producer: 'PrivyTools Local DOCX Engine',
      title: sanitizeFileNameStem(docx.name, fallback: 'Document'),
    );

    pdfDoc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(_pageMarginPoints),
        theme: pw.ThemeData.withFont(
          base: pw.Font.helvetica(),
          bold: pw.Font.helveticaBold(),
          italic: pw.Font.helveticaOblique(),
          boldItalic: pw.Font.helveticaBoldOblique(),
        ),
        build: (pw.Context pdfContext) => widgets,
      ),
    );

    final pdfBytes = await pdfDoc.save();

    checkCancelled();
    onProgress?.call('Saving PDF file...', 0.95);

    final baseName =
        (customFileName != null && customFileName.trim().isNotEmpty)
            ? sanitizeFileNameStem(
                customFileName.trim(),
                fallback: 'privytools_doc',
              )
            : sanitizeFileNameStem(docx.name, fallback: 'document');
    final outputFileName = buildOutputFileName(
      originalName: baseName,
      suffix: 'pdf',
      extension: 'pdf',
    );

    final savedFile = await _fileService.saveOutput(
      subfolder: 'PDF',
      fileName: outputFileName,
      bytes: pdfBytes,
      mimeType: 'application/pdf',
    );

    onProgress?.call('Completed', 1.0);

    return WordToPdfResult(
      outputFile: savedFile,
      pageCount: pdfDoc.document.pdfPageList.pages.length,
      paragraphCount: paragraphCount,
      tableCount: tableCount,
      embeddedImageCount: context.renderedImageCount,
      warnings: warnings,
    );
  }

  _ParsedDocxArchive _parseDocxArchive(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('The selected DOCX file is empty.');
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0) {
      throw const FormatException(
        'Legacy binary .doc or encrypted Office containers are not supported. Save the file as an unencrypted .docx first.',
      );
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException(
        'The selected file is corrupted or not a valid ZIP-based DOCX archive.',
      );
    }

    final entries = <String, Uint8List>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final normalized = _normalizeArchivePath(file.name);
      entries[normalized] = file.content;
    }

    if (entries.containsKey('encryptioninfo') ||
        entries.containsKey('encryptedpackage')) {
      throw const FormatException(
        'Password-protected or encrypted DOCX files are not supported.',
      );
    }

    final docBytes = entries['word/document.xml'];
    if (docBytes == null || docBytes.isEmpty) {
      throw const FormatException(
        'Missing word/document.xml. The file is not a valid Word (.docx) document.',
      );
    }

    final XmlDocument documentXml;
    try {
      final xmlText = utf8.decode(docBytes, allowMalformed: false);
      documentXml = XmlDocument.parse(xmlText);
    } catch (_) {
      throw const FormatException(
        'The document XML inside this DOCX file is malformed or unreadable.',
      );
    }

    return _ParsedDocxArchive(entries: entries, documentXml: documentXml);
  }

  Map<String, _DocxStyle> _parseStyles(Uint8List? styleBytes) {
    final result = <String, _DocxStyle>{};
    if (styleBytes == null || styleBytes.isEmpty) return result;

    try {
      final doc = XmlDocument.parse(utf8.decode(styleBytes, allowMalformed: true));
      for (final styleEl in doc.findAllElements('*')) {
        if (styleEl.name.local != 'style') continue;
        final id = _getAttribute(styleEl, 'styleId');
        if (id == null || id.isEmpty) continue;

        final nameEl = _findFirstChildByLocalName(styleEl, 'name');
        final styleName = nameEl != null ? _getAttribute(nameEl, 'val') : null;
        final basedOnEl = _findFirstChildByLocalName(styleEl, 'basedOn');
        final basedOn = basedOnEl != null ? _getAttribute(basedOnEl, 'val') : null;

        final pPr = _findFirstChildByLocalName(styleEl, 'pPr');
        int? outlineLevel;
        if (pPr != null) {
          final outlineEl = _findFirstChildByLocalName(pPr, 'outlineLvl');
          final rawLevel = outlineEl != null ? _getAttribute(outlineEl, 'val') : null;
          if (rawLevel != null) {
            outlineLevel = int.tryParse(rawLevel);
          }
        }

        final rPr = _findFirstChildByLocalName(styleEl, 'rPr');
        final runProps = rPr != null ? _parseRunProperties(rPr) : const _RunStyle();

        result[id] = _DocxStyle(
          id: id,
          name: styleName,
          basedOn: basedOn,
          outlineLevel: outlineLevel,
          runStyle: runProps,
        );
      }
    } catch (_) {
      // Optional styles.xml; ignore malformed style definitions gracefully.
    }
    return result;
  }

  _DocxNumbering _parseNumbering(Uint8List? numberingBytes) {
    final abstractFormats = <String, Map<int, String>>{};
    final numToAbstract = <String, String>{};

    if (numberingBytes == null || numberingBytes.isEmpty) {
      return _DocxNumbering(
        abstractFormats: abstractFormats,
        numToAbstract: numToAbstract,
      );
    }

    try {
      final doc = XmlDocument.parse(
        utf8.decode(numberingBytes, allowMalformed: true),
      );
      for (final element in doc.rootElement.childElements) {
        if (element.name.local == 'abstractNum') {
          final abstractId = _getAttribute(element, 'abstractNumId');
          if (abstractId == null) continue;
          final levels = <int, String>{};
          for (final lvl in element.childElements) {
            if (lvl.name.local != 'lvl') continue;
            final ilvl = int.tryParse(_getAttribute(lvl, 'ilvl') ?? '') ?? 0;
            final numFmt = _findFirstChildByLocalName(lvl, 'numFmt');
            final fmtVal =
                (numFmt != null ? _getAttribute(numFmt, 'val') : null) ??
                    'bullet';
            levels[ilvl] = fmtVal;
          }
          abstractFormats[abstractId] = levels;
        } else if (element.name.local == 'num') {
          final numId = _getAttribute(element, 'numId');
          final absRef = _findFirstChildByLocalName(element, 'abstractNumId');
          final abstractId =
              absRef != null ? _getAttribute(absRef, 'val') : null;
          if (numId != null && abstractId != null) {
            numToAbstract[numId] = abstractId;
          }
        }
      }
    } catch (_) {
      // Ignore malformed numbering.xml; list items still render as bullets.
    }

    return _DocxNumbering(
      abstractFormats: abstractFormats,
      numToAbstract: numToAbstract,
    );
  }

  Map<String, String> _parseRelationships(Uint8List? relsBytes) {
    final map = <String, String>{};
    if (relsBytes == null || relsBytes.isEmpty) return map;

    try {
      final doc = XmlDocument.parse(utf8.decode(relsBytes, allowMalformed: true));
      for (final rel in doc.rootElement.childElements) {
        if (rel.name.local != 'Relationship') continue;
        final id = rel.getAttribute('Id');
        final target = rel.getAttribute('Target');
        if (id != null && target != null && target.isNotEmpty) {
          map[id] = _resolveWordTargetPath(target);
        }
      }
    } catch (_) {
      // Ignore malformed relationships.
    }
    return map;
  }

  List<pw.Widget> _buildParagraphWidgets(
    XmlElement p,
    _RenderContext ctx, {
    bool inTableCell = false,
  }) {
    final result = <pw.Widget>[];
    final pPr = _findFirstChildByLocalName(p, 'pPr');

    // Explicit page break before paragraph (outside table cells).
    if (!inTableCell &&
        pPr != null &&
        _findFirstChildByLocalName(pPr, 'pageBreakBefore') != null) {
      result.add(pw.NewPage());
    }

    // Resolve paragraph style and heading level.
    final pStyleEl = pPr != null ? _findFirstChildByLocalName(pPr, 'pStyle') : null;
    final styleId = pStyleEl != null ? _getAttribute(pStyleEl, 'val') : null;
    final resolvedHeading = _resolveHeadingLevel(styleId, ctx.styles);
    final baseRunStyle = _resolveStyleRun(styleId, ctx.styles, resolvedHeading);

    // Alignment
    final jcEl = pPr != null ? _findFirstChildByLocalName(pPr, 'jc') : null;
    final jcVal = jcEl != null ? _getAttribute(jcEl, 'val') : null;
    final textAlign = _mapTextAlign(jcVal);

    // Spacing
    final spacingEl =
        pPr != null ? _findFirstChildByLocalName(pPr, 'spacing') : null;
    final spaceBefore = _twipsToPoints(
      spacingEl != null ? _getAttribute(spacingEl, 'before') : null,
      max: 24,
    );
    final spaceAfter = _twipsToPoints(
      spacingEl != null ? _getAttribute(spacingEl, 'after') : null,
      fallback: resolvedHeading != null ? 6.0 : (inTableCell ? 2.0 : 5.0),
      max: 24,
    );

    // Indentation
    final indEl = pPr != null ? _findFirstChildByLocalName(pPr, 'ind') : null;
    double leftIndent = _twipsToPoints(
      indEl != null ? _getAttribute(indEl, 'left') : null,
      max: inTableCell ? 24 : 120,
    );

    // List numbering / bullet
    String? listMarker;
    final numPr = pPr != null ? _findFirstChildByLocalName(pPr, 'numPr') : null;
    if (numPr != null) {
      final ilvlEl = _findFirstChildByLocalName(numPr, 'ilvl');
      final numIdEl = _findFirstChildByLocalName(numPr, 'numId');
      final ilvl = int.tryParse(
            (ilvlEl != null ? _getAttribute(ilvlEl, 'val') : null) ?? '0',
          ) ??
          0;
      final numId = numIdEl != null ? _getAttribute(numIdEl, 'val') : null;

      if (numId != null && numId != '0') {
        listMarker = ctx.nextListMarker(numId: numId, ilvl: ilvl);
        leftIndent = math.max(leftIndent, (ilvl + 1) * (inTableCell ? 10.0 : 16.0));
      }
    }

    // Collect inline spans and any embedded images / page breaks inside runs.
    final currentSpans = <pw.InlineSpan>[];
    final pendingImages = <pw.Widget>[];

    void flushParagraphText() {
      final marker = listMarker;
      if (currentSpans.isEmpty && marker == null) return;
      final rich = pw.RichText(
        textAlign: textAlign,
        text: pw.TextSpan(
          style: baseRunStyle.toPdfTextStyle(),
          children: List<pw.InlineSpan>.from(currentSpans),
        ),
      );

      final pw.Widget paragraphContent = marker != null
          ? pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 18,
                  child: pw.Text(
                    marker,
                    style: baseRunStyle.toPdfTextStyle(),
                  ),
                ),
                pw.Expanded(child: rich),
              ],
            )
          : rich;

      result.add(
        pw.Padding(
          padding: pw.EdgeInsets.only(
            left: leftIndent,
            top: spaceBefore,
            bottom: spaceAfter,
          ),
          child: paragraphContent,
        ),
      );
      currentSpans.clear();
      listMarker = null;
    }

    void processRunElement(XmlElement r, {bool isHyperlink = false}) {
      final rPr = _findFirstChildByLocalName(r, 'rPr');
      var runStyle = baseRunStyle.merge(
        rPr != null ? _parseRunProperties(rPr) : const _RunStyle(),
      );
      if (isHyperlink) {
        runStyle = runStyle.copyWith(
          underline: true,
          color: const PdfColor.fromInt(0xFF1D4ED8),
        );
      }

      for (final node in r.childElements) {
        final nodeName = node.name.local;
        if (nodeName == 't' || nodeName == 'delText') {
          final text = _sanitizePdfText(node.innerText);
          if (text.isNotEmpty) {
            currentSpans.add(
              pw.TextSpan(
                text: text,
                style: runStyle.toPdfTextStyle(),
              ),
            );
          }
        } else if (nodeName == 'tab') {
          currentSpans.add(
            pw.TextSpan(text: '    ', style: runStyle.toPdfTextStyle()),
          );
        } else if (nodeName == 'br' || nodeName == 'cr') {
          final brType = _getAttribute(node, 'type');
          if (!inTableCell && brType == 'page') {
            flushParagraphText();
            if (pendingImages.isNotEmpty) {
              result.addAll(pendingImages);
              pendingImages.clear();
            }
            result.add(pw.NewPage());
          } else {
            currentSpans.add(
              pw.TextSpan(text: '\n', style: runStyle.toPdfTextStyle()),
            );
          }
        } else if (nodeName == 'drawing' || nodeName == 'pict') {
          final imageWidget = _buildEmbeddedImageWidget(node, ctx, inTableCell);
          if (imageWidget != null) {
            pendingImages.add(imageWidget);
          }
        }
      }
    }

    for (final child in p.childElements) {
      final local = child.name.local;
      if (local == 'r') {
        processRunElement(child);
      } else if (local == 'hyperlink') {
        for (final sub in child.childElements) {
          if (sub.name.local == 'r') {
            processRunElement(sub, isHyperlink: true);
          }
        }
      } else if (local == 'oMath' || local == 'oMathPara') {
        ctx.hasEquationsOrCharts = true;
      }
    }

    flushParagraphText();
    if (pendingImages.isNotEmpty) {
      result.addAll(pendingImages);
    }

    // Preserve blank spacing lines when a paragraph has neither text nor images.
    if (result.isEmpty && !inTableCell) {
      result.add(pw.SizedBox(height: 8));
    }

    return result;
  }

  pw.Widget? _buildEmbeddedImageWidget(
    XmlElement drawingOrPict,
    _RenderContext ctx,
    bool inTableCell,
  ) {
    String? relId;
    for (final el in drawingOrPict.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'blip') {
        relId = _getAttribute(el, 'embed') ?? _getAttribute(el, 'link');
        if (relId != null) break;
      } else if (el.name.local == 'imagedata') {
        relId = _getAttribute(el, 'id');
        if (relId != null) break;
      } else if (el.name.local == 'chart') {
        ctx.hasEquationsOrCharts = true;
      }
    }

    if (relId == null) return null;
    final targetPath = ctx.relationships[relId];
    if (targetPath == null) return null;

    final imageBytes = ctx.entries[targetPath];
    if (imageBytes == null || imageBytes.isEmpty) return null;

    // Extract optional extent dimensions (in EMUs: 12700 EMUs = 1 pt).
    double? requestedWidth;
    double? requestedHeight;
    for (final el in drawingOrPict.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'extent') {
        final cx = double.tryParse(el.getAttribute('cx') ?? '');
        final cy = double.tryParse(el.getAttribute('cy') ?? '');
        if (cx != null && cx > 0) requestedWidth = cx / 12700.0;
        if (cy != null && cy > 0) requestedHeight = cy / 12700.0;
        break;
      }
    }

    try {
      final pdfImage = pw.MemoryImage(imageBytes);
      ctx.renderedImageCount++;

      final maxW = inTableCell ? ctx.maxContentWidth * 0.45 : ctx.maxContentWidth;
      final maxH = inTableCell
          ? ctx.maxContentHeight * 0.35
          : ctx.maxContentHeight * 0.72;

      double? targetW = requestedWidth ?? (pdfImage.width?.toDouble());
      double? targetH = requestedHeight ?? (pdfImage.height?.toDouble());

      if (targetW != null && targetH != null && targetW > 0 && targetH > 0) {
        final scaleW = targetW > maxW ? maxW / targetW : 1.0;
        final scaleH = targetH > maxH ? maxH / targetH : 1.0;
        final scale = math.min(scaleW, scaleH);
        targetW *= scale;
        targetH *= scale;
      }

      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 6),
        child: pw.Image(
          pdfImage,
          width: targetW,
          height: targetH,
          fit: pw.BoxFit.contain,
        ),
      );
    } catch (_) {
      ctx.skippedMediaCount++;
      return null;
    }
  }

  pw.Widget? _buildTableWidget(XmlElement tbl, _RenderContext ctx) {
    final rowElements =
        tbl.childElements.where((el) => el.name.local == 'tr').toList();
    if (rowElements.isEmpty) return null;

    final parsedRows = <List<XmlElement>>[];
    int maxCols = 0;

    for (final tr in rowElements) {
      final cells =
          tr.childElements.where((el) => el.name.local == 'tc').toList();
      if (cells.isNotEmpty) {
        parsedRows.add(cells);
        if (cells.length > maxCols) maxCols = cells.length;
      }
    }

    if (parsedRows.isEmpty || maxCols == 0) return null;

    // Optional column weights from tblGrid/gridCol.
    final columnWidths = <int, pw.TableColumnWidth>{};
    final tblGrid = _findFirstChildByLocalName(tbl, 'tblGrid');
    if (tblGrid != null) {
      final gridCols =
          tblGrid.childElements.where((el) => el.name.local == 'gridCol').toList();
      if (gridCols.length == maxCols) {
        for (int c = 0; c < gridCols.length; c++) {
          final w = double.tryParse(_getAttribute(gridCols[c], 'w') ?? '');
          if (w != null && w > 0) {
            columnWidths[c] = pw.FlexColumnWidth(w);
          }
        }
      }
    }

    final tableRows = <pw.TableRow>[];
    for (int rIdx = 0; rIdx < parsedRows.length; rIdx++) {
      final rowCells = parsedRows[rIdx];
      final trEl = rowElements[rIdx];
      final trPr = _findFirstChildByLocalName(trEl, 'trPr');
      final isExplicitHeader =
          trPr != null && _findFirstChildByLocalName(trPr, 'tblHeader') != null;

      final children = <pw.Widget>[];
      for (int cIdx = 0; cIdx < maxCols; cIdx++) {
        if (cIdx >= rowCells.length) {
          children.add(pw.SizedBox());
          continue;
        }
        final tc = rowCells[cIdx];
        final tcPr = _findFirstChildByLocalName(tc, 'tcPr');
        final shdEl =
            tcPr != null ? _findFirstChildByLocalName(tcPr, 'shd') : null;
        final fillHex = shdEl != null ? _getAttribute(shdEl, 'fill') : null;
        final cellBg = _parseSafeLightFill(fillHex) ??
            (isExplicitHeader ? const PdfColor.fromInt(0xFFF1F5F9) : null);

        final cellWidgets = <pw.Widget>[];
        for (final child in tc.childElements) {
          if (child.name.local == 'p') {
            cellWidgets.addAll(
              _buildParagraphWidgets(child, ctx, inTableCell: true),
            );
          }
        }

        children.add(
          pw.Container(
            color: cellBg,
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            child: cellWidgets.isEmpty
                ? pw.SizedBox()
                : pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: cellWidgets,
                  ),
          ),
        );
      }

      tableRows.add(pw.TableRow(children: children));
    }

    return pw.Table(
      border: pw.TableBorder.all(
        color: const PdfColor.fromInt(0xFFCBD5E1),
        width: 0.7,
      ),
      columnWidths: columnWidths.isEmpty ? null : columnWidths,
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
      children: tableRows,
    );
  }

  int? _resolveHeadingLevel(String? styleId, Map<String, _DocxStyle> styles) {
    if (styleId == null || styleId.isEmpty) return null;

    String? currentId = styleId;
    final visited = <String>{};

    while (currentId != null && visited.add(currentId)) {
      final lowerId = currentId.toLowerCase();
      if (lowerId == 'title') return 1;
      if (lowerId == 'subtitle') return 2;

      final match = RegExp(r'^heading\s*([1-6])$').firstMatch(lowerId);
      if (match != null) {
        return int.tryParse(match.group(1)!);
      }

      final style = styles[currentId];
      if (style == null) break;

      final styleNameLower = style.name?.toLowerCase() ?? '';
      if (styleNameLower == 'title') return 1;
      if (styleNameLower == 'subtitle') return 2;
      final nameMatch =
          RegExp(r'^heading\s*([1-6])$').firstMatch(styleNameLower);
      if (nameMatch != null) {
        return int.tryParse(nameMatch.group(1)!);
      }
      if (style.outlineLevel != null &&
          style.outlineLevel! >= 0 &&
          style.outlineLevel! <= 5) {
        return style.outlineLevel! + 1;
      }

      currentId = style.basedOn;
    }
    return null;
  }

  _RunStyle _resolveStyleRun(
    String? styleId,
    Map<String, _DocxStyle> styles,
    int? headingLevel,
  ) {
    var result = const _RunStyle(
      fontSize: 11,
      color: PdfColors.black,
    );

    if (styleId != null && styles.containsKey(styleId)) {
      final chain = <_DocxStyle>[];
      String? cur = styleId;
      final visited = <String>{};
      while (cur != null && visited.add(cur)) {
        final s = styles[cur];
        if (s == null) break;
        chain.add(s);
        cur = s.basedOn;
      }
      for (final style in chain.reversed) {
        result = result.merge(style.runStyle);
      }
    }

    if (headingLevel != null) {
      final headingSizes = {
        1: 20.0,
        2: 16.0,
        3: 13.5,
        4: 12.0,
        5: 11.5,
        6: 11.0,
      };
      result = result.copyWith(
        bold: true,
        fontSize: result.explicitFontSize ? result.fontSize : headingSizes[headingLevel],
      );
    }

    return result;
  }

  _RunStyle _parseRunProperties(XmlElement rPr) {
    bool? bold;
    bool? italic;
    bool? underline;
    bool? strike;
    double? fontSize;
    PdfColor? color;

    for (final prop in rPr.childElements) {
      switch (prop.name.local) {
        case 'b':
          bold = _parseBoolToggle(prop);
        case 'i':
          italic = _parseBoolToggle(prop);
        case 'u':
          final val = _getAttribute(prop, 'val')?.toLowerCase();
          underline = val != 'none' && val != '0' && val != 'false';
        case 'strike':
        case 'dstrike':
          strike = _parseBoolToggle(prop);
        case 'sz':
          final halfPts = double.tryParse(_getAttribute(prop, 'val') ?? '');
          if (halfPts != null && halfPts > 0) {
            fontSize = (halfPts / 2.0).clamp(7.0, 48.0);
          }
        case 'color':
          color = _parseSafeInkColor(_getAttribute(prop, 'val'));
      }
    }

    return _RunStyle(
      bold: bold,
      italic: italic,
      underline: underline,
      strike: strike,
      fontSize: fontSize,
      explicitFontSize: fontSize != null,
      color: color,
    );
  }

  static bool _parseBoolToggle(XmlElement element) {
    final val = _getAttribute(element, 'val')?.toLowerCase();
    if (val == null) return true;
    return val != '0' && val != 'false' && val != 'off';
  }

  static pw.TextAlign _mapTextAlign(String? jc) {
    switch (jc?.toLowerCase()) {
      case 'center':
        return pw.TextAlign.center;
      case 'right':
      case 'end':
        return pw.TextAlign.right;
      case 'both':
      case 'distribute':
        return pw.TextAlign.justify;
      default:
        return pw.TextAlign.left;
    }
  }

  static double _twipsToPoints(
    String? raw, {
    double fallback = 0.0,
    double max = 120.0,
  }) {
    if (raw == null || raw.isEmpty) return fallback;
    final twips = double.tryParse(raw);
    if (twips == null || twips < 0) return fallback;
    return (twips / 20.0).clamp(0.0, max);
  }

  static PdfColor? _parseSafeInkColor(String? hex) {
    if (hex == null || hex.isEmpty || hex.toLowerCase() == 'auto') {
      return null;
    }
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length != 6) return null;
    final rgb = int.tryParse(cleaned, radix: 16);
    if (rgb == null) return null;

    final r = (rgb >> 16) & 0xFF;
    final g = (rgb >> 8) & 0xFF;
    final b = rgb & 0xFF;
    // Prevent nearly white text from becoming invisible on white PDF pages.
    final luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;
    if (luminance > 0.88) return PdfColors.black;

    return PdfColor.fromInt(0xFF000000 | rgb);
  }

  static PdfColor? _parseSafeLightFill(String? hex) {
    if (hex == null || hex.isEmpty || hex.toLowerCase() == 'auto') {
      return null;
    }
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length != 6) return null;
    final rgb = int.tryParse(cleaned, radix: 16);
    if (rgb == null || rgb == 0xFFFFFF) return null;
    return PdfColor.fromInt(0xFF000000 | rgb);
  }

  static String _sanitizePdfText(String input) {
    if (input.isEmpty) return '';
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      switch (rune) {
        case 0x00A0: // non-breaking space
          buffer.write(' ');
        case 0x200B: // zero-width space
        case 0x200C:
        case 0x200D:
        case 0xFEFF:
          break;
        case 0x2013: // en dash
          buffer.write('-');
        case 0x2014: // em dash
          buffer.write('--');
        case 0x2018:
        case 0x2019:
          buffer.write("'");
        case 0x201C:
        case 0x201D:
          buffer.write('"');
        case 0x2022: // bullet
          buffer.write('- ');
        case 0x2026: // ellipsis
          buffer.write('...');
        case 0x2192:
          buffer.write('->');
        case 0x2190:
          buffer.write('<-');
        case 0x2713:
        case 0x2714:
          buffer.write('[v]');
        case 0x09:
          buffer.write('    ');
        case 0x0A:
        case 0x0D:
          buffer.writeCharCode(rune);
        default:
          // Keep standard Latin-1 printable characters supported by Helvetica Type1.
          if ((rune >= 0x20 && rune <= 0x7E) ||
              (rune >= 0xA1 && rune <= 0xFF)) {
            buffer.writeCharCode(rune);
          } else {
            buffer.write('?');
          }
      }
    }
    return buffer.toString();
  }

  static String _normalizeArchivePath(String rawPath) {
    var path = rawPath.replaceAll('\\', '/').trim();
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    return path.toLowerCase();
  }

  static String _resolveWordTargetPath(String target) {
    var cleaned = target.replaceAll('\\', '/').trim();
    if (cleaned.startsWith('/')) {
      return _normalizeArchivePath(cleaned);
    }
    if (cleaned.startsWith('../')) {
      cleaned = cleaned.substring(3);
      return _normalizeArchivePath(cleaned);
    }
    if (cleaned.startsWith('word/')) {
      return _normalizeArchivePath(cleaned);
    }
    return _normalizeArchivePath('word/$cleaned');
  }

  static XmlElement? _findFirstChildByLocalName(
    XmlElement parent,
    String localName,
  ) {
    for (final child in parent.childElements) {
      if (child.name.local == localName) return child;
    }
    return null;
  }

  static int _estimatePdfPageCount(Uint8List pdfBytes) {
    try {
      final raw = latin1.decode(pdfBytes, allowInvalid: true);
      return RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(raw).length;
    } catch (_) {
      return 0;
    }
  }

  static String? _getAttribute(XmlElement element, String localName) {
    for (final attr in element.attributes) {
      if (attr.name.local == localName) return attr.value;
    }
    return null;
  }
}

class _ParsedDocxArchive {
  const _ParsedDocxArchive({
    required this.entries,
    required this.documentXml,
  });

  final Map<String, Uint8List> entries;
  final XmlDocument documentXml;
}

class _DocxStyle {
  const _DocxStyle({
    required this.id,
    required this.runStyle,
    this.name,
    this.basedOn,
    this.outlineLevel,
  });

  final String id;
  final String? name;
  final String? basedOn;
  final int? outlineLevel;
  final _RunStyle runStyle;
}

class _DocxNumbering {
  const _DocxNumbering({
    required this.abstractFormats,
    required this.numToAbstract,
  });

  final Map<String, Map<int, String>> abstractFormats;
  final Map<String, String> numToAbstract;

  String formatFor(String numId, int ilvl) {
    final absId = numToAbstract[numId];
    if (absId == null) return 'bullet';
    return abstractFormats[absId]?[ilvl] ?? 'bullet';
  }
}

class _RenderContext {
  _RenderContext({
    required this.styles,
    required this.numbering,
    required this.relationships,
    required this.entries,
    required this.listCounters,
    required this.warnings,
    required this.maxContentWidth,
    required this.maxContentHeight,
  });

  final Map<String, _DocxStyle> styles;
  final _DocxNumbering numbering;
  final Map<String, String> relationships;
  final Map<String, Uint8List> entries;
  final Map<String, Map<int, int>> listCounters;
  final List<String> warnings;
  final double maxContentWidth;
  final double maxContentHeight;

  int renderedImageCount = 0;
  int skippedMediaCount = 0;
  bool hasEquationsOrCharts = false;

  String nextListMarker({required String numId, required int ilvl}) {
    final fmt = numbering.formatFor(numId, ilvl).toLowerCase();
    if (fmt == 'bullet' || fmt == 'none') {
      return ilvl == 0 ? '-' : '*';
    }

    final levelMap = listCounters.putIfAbsent(numId, () => <int, int>{});
    final nextVal = (levelMap[ilvl] ?? 0) + 1;
    levelMap[ilvl] = nextVal;
    levelMap.removeWhere((level, _) => level > ilvl);

    switch (fmt) {
      case 'lowerletter':
        return '${_toAlpha(nextVal).toLowerCase()}.';
      case 'upperletter':
        return '${_toAlpha(nextVal).toUpperCase()}.';
      case 'lowerroman':
        return '${_toRoman(nextVal).toLowerCase()}.';
      case 'upperroman':
        return '${_toRoman(nextVal).toUpperCase()}.';
      default:
        return '$nextVal.';
    }
  }

  static String _toAlpha(int n) {
    var value = n;
    final chars = <int>[];
    while (value > 0) {
      value--;
      chars.add(65 + (value % 26));
      value ~/= 26;
    }
    return String.fromCharCodes(chars.reversed);
  }

  static String _toRoman(int n) {
    if (n <= 0 || n >= 4000) return '$n';
    const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
    const numerals = [
      'M',
      'CM',
      'D',
      'CD',
      'C',
      'XC',
      'L',
      'XL',
      'X',
      'IX',
      'V',
      'IV',
      'I',
    ];
    var rem = n;
    final sb = StringBuffer();
    for (int i = 0; i < values.length; i++) {
      while (rem >= values[i]) {
        sb.write(numerals[i]);
        rem -= values[i];
      }
    }
    return sb.toString();
  }
}

class _RunStyle {
  const _RunStyle({
    this.bold,
    this.italic,
    this.underline,
    this.strike,
    this.fontSize,
    this.explicitFontSize = false,
    this.color,
  });

  final bool? bold;
  final bool? italic;
  final bool? underline;
  final bool? strike;
  final double? fontSize;
  final bool explicitFontSize;
  final PdfColor? color;

  _RunStyle copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    double? fontSize,
    bool? explicitFontSize,
    PdfColor? color,
  }) {
    return _RunStyle(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      strike: strike ?? this.strike,
      fontSize: fontSize ?? this.fontSize,
      explicitFontSize: explicitFontSize ?? this.explicitFontSize,
      color: color ?? this.color,
    );
  }

  _RunStyle merge(_RunStyle other) {
    return _RunStyle(
      bold: other.bold ?? bold,
      italic: other.italic ?? italic,
      underline: other.underline ?? underline,
      strike: other.strike ?? strike,
      fontSize: other.fontSize ?? fontSize,
      explicitFontSize: other.explicitFontSize || explicitFontSize,
      color: other.color ?? color,
    );
  }

  pw.TextStyle toPdfTextStyle() {
    final isBold = bold ?? false;
    final isItalic = italic ?? false;
    final pw.FontWeight weight =
        isBold ? pw.FontWeight.bold : pw.FontWeight.normal;
    final pw.FontStyle style =
        isItalic ? pw.FontStyle.italic : pw.FontStyle.normal;

    final decorations = <pw.TextDecoration>[];
    if (underline ?? false) decorations.add(pw.TextDecoration.underline);
    if (strike ?? false) decorations.add(pw.TextDecoration.lineThrough);

    return pw.TextStyle(
      fontWeight: weight,
      fontStyle: style,
      fontSize: fontSize ?? 11,
      color: color ?? PdfColors.black,
      decoration: decorations.isEmpty
          ? pw.TextDecoration.none
          : pw.TextDecoration.combine(decorations),
    );
  }
}
