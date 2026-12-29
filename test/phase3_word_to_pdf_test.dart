import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:privytools/core/services/local_file_service.dart';
import 'package:privytools/core/theme/app_theme.dart';
import 'package:privytools/core/theme/theme_controller.dart';
import 'package:privytools/features/settings/settings_screen.dart';
import 'package:privytools/features/word_to_pdf/android_html_pdf_renderer.dart';
import 'package:privytools/features/word_to_pdf/convertapi_client.dart';
import 'package:privytools/features/word_to_pdf/docx_html_builder.dart';
import 'package:privytools/features/word_to_pdf/gotenberg_client.dart';
import 'package:privytools/features/word_to_pdf/word_to_pdf_preferences.dart';
import 'package:privytools/features/word_to_pdf/word_to_pdf_screen.dart';
import 'package:privytools/features/word_to_pdf/word_to_pdf_service.dart';

final Uint8List _validPngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x60, 0x60, 0x60,
  0x00, 0x00, 0x00, 0x05, 0x00, 0x01, 0xA5, 0xF6, 0x45, 0x40, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Uint8List _buildDocxArchive({
  required String documentBodyXml,
  String? stylesXml,
  String? numberingXml,
  String? relsXml,
  Map<String, Uint8List> extraEntries = const {},
}) {
  final archive = Archive();

  void addUtf8(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  addUtf8(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Default Extension="png" ContentType="image/png"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '</Types>',
  );

  addUtf8(
    'word/document.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:document '
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
    '<w:body>$documentBodyXml</w:body>'
    '</w:document>',
  );

  if (stylesXml != null) addUtf8('word/styles.xml', stylesXml);
  if (numberingXml != null) addUtf8('word/numbering.xml', numberingXml);
  if (relsXml != null) addUtf8('word/_rels/document.xml.rels', relsXml);

  for (final entry in extraEntries.entries) {
    archive.addFile(
      ArchiveFile(entry.key, entry.value.length, entry.value),
    );
  }

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class _FakeDocxFileService implements LocalFileService {
  _FakeDocxFileService({required this.tempDir, this.useMemoryOnly = false});

  final Directory tempDir;
  final bool useMemoryOnly;
  Future<PickedDocxData?> Function()? onPickDocx;
  bool failWrite = false;
  SavedOutputFile? openedOutput;
  SavedOutputFile? sharedOutput;
  String? exportedFileName;

  @override
  Future<PickedDocxData?> pickSingleDocx() async {
    if (onPickDocx != null) return onPickDocx!();
    return null;
  }

  @override
  Future<PickedImageData?> pickSingleImage() async => null;

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async =>
      const ImagePickBatchResult(
        picked: [],
        skippedNames: [],
        wasCancelled: true,
      );

  @override
  Future<({int width, int height})?> readImageDimensions(Uint8List bytes) async =>
      null;

  @override
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    if (failWrite) {
      throw const FileSystemException('Simulated storage error');
    }
    if (useMemoryOnly) {
      final virtualPath = '${tempDir.path}/$subfolder/$fileName';
      return SavedOutputFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        locationLabel: virtualPath,
        localPath: virtualPath,
      );
    }
    final outDir = Directory('${tempDir.path}/$subfolder');
    await outDir.create(recursive: true);
    final file = File('${outDir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return SavedOutputFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      locationLabel: file.path,
      localPath: file.path,
    );
  }

  @override
  Future<bool> exportCopy(SavedOutputFile output) async {
    exportedFileName = output.fileName;
    return true;
  }

  @override
  Future<FileOpenOutcome> openOutput(SavedOutputFile output) async {
    openedOutput = output;
    return const FileOpenOutcome(FileOpenStatus.success);
  }

  @override
  Future<void> shareOutput(SavedOutputFile output) async {
    sharedOutput = output;
  }

  @override
  Future<void> clearTemporaryFiles() async {}
}

class _FakeConvertApiClient implements ConvertApiClient {
  Uint8List? responsePdfBytes;
  Exception? errorToThrow;
  int? simulatedServerQuotaUsed;
  int callCount = 0;
  String? lastToken;
  String? lastProxyBaseUrl;
  String? lastFileName;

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
    callCount++;
    lastToken = apiToken;
    lastProxyBaseUrl = proxyBaseUrl;
    lastFileName = fileName;
    if (isCancelled?.call() ?? false) {
      throw const ConvertApiException('Konversi dibatalkan.');
    }
    if (errorToThrow != null) throw errorToThrow!;
    if (simulatedServerQuotaUsed != null) {
      onServerQuotaUsed?.call(simulatedServerQuotaUsed!);
    }
    return responsePdfBytes ??
        Uint8List.fromList(utf8.encode('%PDF-1.4\n/Type /Page\n%%EOF'));
  }
}

class _FakeGotenbergClient implements GotenbergClient {
  Uint8List? responsePdfBytes;
  Exception? errorToThrow;
  int callCount = 0;
  String? lastBaseUrl;
  bool? lastUseProxyRoute;
  String? lastFileName;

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
    callCount++;
    lastBaseUrl = baseUrl;
    lastUseProxyRoute = useProxyRoute;
    lastFileName = fileName;
    if (isCancelled?.call() ?? false) {
      throw const GotenbergException('Konversi dibatalkan.');
    }
    if (errorToThrow != null) throw errorToThrow!;
    return responsePdfBytes ??
        Uint8List.fromList(utf8.encode('%PDF-1.4\n/Type /Page\n%%EOF'));
  }
}

class _FakeHtmlToPdfRenderer implements HtmlToPdfRenderer {
  String? lastHtml;
  double? lastWidth;
  double? lastHeight;
  Uint8List? responsePdfBytes;
  int callCount = 0;

  @override
  Future<Uint8List?> renderHtmlToPdf({
    required String html,
    required double pageWidthPt,
    required double pageHeightPt,
  }) async {
    callCount++;
    lastHtml = html;
    lastWidth = pageWidthPt;
    lastHeight = pageHeightPt;
    return responsePdfBytes;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeDocxFileService fakeFileService;
  late _FakeConvertApiClient fakeConvertApiClient;
  late _FakeGotenbergClient fakeGotenbergClient;
  late WordToPdfPreferences preferences;
  late WordToPdfService service;
  late DateTime fakeNow;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fakeNow = DateTime(2026, 12, 29, 10, 0);
    tempDir = await Directory.systemTemp.createTemp('privytools_phase3_test_');
    fakeFileService = _FakeDocxFileService(tempDir: tempDir);
    fakeConvertApiClient = _FakeConvertApiClient();
    fakeGotenbergClient = _FakeGotenbergClient();
    preferences = WordToPdfPreferences(clock: () => fakeNow);
    await preferences.load(force: true);
    service = WordToPdfService(
      fileService: fakeFileService,
      convertApiClient: fakeConvertApiClient,
      gotenbergClient: fakeGotenbergClient,
      preferences: preferences,
      defaultConvertApiTokenOverride: 'owner-test-token-1234',
      defaultGotenbergUrlOverride: 'https://gotenberg.example.test',
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('WordToPdfService', () {
    test('does not hardcode secret ConvertAPI token in source code', () {
      expect(WordToPdfService.defaultConvertApiToken, isEmpty);
    });

    test('converts simple DOCX to valid single-page PDF locally', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml:
            '<w:p><w:r><w:t>Hello PrivyTools Phase 3.</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'simple_note.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      final result = await service.convertToPdf(docx: picked);

      expect(result.pageCount, 1);
      expect(result.paragraphCount, 1);
      expect(result.engineUsed, WordToPdfEngine.local);
      expect(result.fileName, startsWith('simple_note_pdf_'));
      expect(result.fileName, endsWith('.pdf'));
      expect(utf8.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
      expect(File(result.outputFile.localPath!).existsSync(), isTrue);
    });

    test('supports multipage DOCX with explicit page breaks', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml:
            '<w:p><w:r><w:t>Page 1 content</w:t></w:r></w:p>'
            '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'
            '<w:p><w:r><w:t>Page 2 content</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>Page 3 content</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'multipage.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      final result = await service.convertToPdf(
        docx: picked,
        pagePreset: WordPdfPagePreset.letter,
      );

      expect(result.pageCount, 3);
      expect(utf8.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
    });

    test('renders headings, inline formatting, lists, and Unicode safely', () async {
      final docxBytes = _buildDocxArchive(
        stylesXml:
            '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/></w:style>'
            '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/></w:style>'
            '</w:styles>',
        numberingXml:
            '<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            '<w:abstractNum w:abstractNumId="10"><w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/></w:lvl></w:abstractNum>'
            '<w:abstractNum w:abstractNumId="20"><w:lvl w:ilvl="0"><w:numFmt w:val="decimal"/></w:lvl></w:abstractNum>'
            '<w:num w:numId="1"><w:abstractNumId w:val="10"/></w:num>'
            '<w:num w:numId="2"><w:abstractNumId w:val="20"/></w:num>'
            '</w:numbering>',
        documentBodyXml:
            '<w:p><w:pPr><w:pStyle w:val="Heading1"/><w:jc w:val="center"/></w:pPr>'
            '<w:r><w:t>Laporan Proyek — Ringkas</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr>'
            '<w:r><w:t>Format Teks</w:t></w:r></w:p>'
            '<w:p>'
            '<w:r><w:rPr><w:b/></w:rPr><w:t>Bold </w:t></w:r>'
            '<w:r><w:rPr><w:i/></w:rPr><w:t>Italic </w:t></w:r>'
            '<w:r><w:rPr><w:u w:val="single"/></w:rPr><w:t>Underline </w:t></w:r>'
            '<w:r><w:rPr><w:strike/></w:rPr><w:t>Strike</w:t></w:r>'
            '<w:r><w:t> • “kutipan” → ✓ 🚀</w:t></w:r>'
            '</w:p>'
            '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>'
            '<w:r><w:t>Bullet item</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="2"/></w:numPr></w:pPr>'
            '<w:r><w:t>Numbered one</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="2"/></w:numPr></w:pPr>'
            '<w:r><w:t>Numbered two</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'formatted.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      final result = await service.convertToPdf(docx: picked);

      expect(result.pageCount, 1);
      expect(result.paragraphCount, 6);
      expect(utf8.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
    });

    test('renders tables and embedded PNG images with header warnings', () async {
      final docxBytes = _buildDocxArchive(
        relsXml:
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/pixel.png"/>'
            '</Relationships>',
        extraEntries: {
          'word/media/pixel.png': _validPngBytes,
          'word/header1.xml': Uint8List.fromList(utf8.encode('<w:hdr/>')),
        },
        documentBodyXml:
            '<w:tbl>'
            '<w:tr><w:trPr><w:tblHeader/></w:trPr>'
            '<w:tc><w:p><w:r><w:t>Col A</w:t></w:r></w:p></w:tc>'
            '<w:tc><w:p><w:r><w:t>Col B</w:t></w:r></w:p></w:tc>'
            '</w:tr>'
            '<w:tr>'
            '<w:tc><w:p><w:r><w:t>Row 1</w:t></w:r></w:p></w:tc>'
            '<w:tc><w:p><w:r><w:t>Value 1</w:t></w:r></w:p></w:tc>'
            '</w:tr>'
            '</w:tbl>'
            '<w:p><w:r><w:drawing><wp:inline><wp:extent cx="635000" cy="635000"/>'
            '<a:graphic><a:graphicData><pic:pic><pic:blipFill>'
            '<a:blip r:embed="rId1"/>'
            '</pic:blipFill></pic:pic></a:graphicData></a:graphic>'
            '</wp:inline></w:drawing></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'table_and_image.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      final summary = service.inspectDocx(docxBytes);
      expect(summary.tableCount, 1);
      expect(summary.imageCount, 1);
      expect(summary.hasHeadersOrFooters, isTrue);
      expect(summary.isComplexDocument, isTrue);

      final result = await service.convertToPdf(docx: picked);
      expect(result.tableCount, 1);
      expect(result.embeddedImageCount, 1);
      expect(result.warnings, isNotEmpty);
      expect(utf8.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
    });

    test('rejects corrupted, legacy .doc, encrypted, and invalid ZIP inputs', () {
      expect(
        () => service.inspectDocx(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<FormatException>()),
      );

      // Legacy OLE2 signature
      expect(
        () => service.inspectDocx(
          Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]),
        ),
        throwsA(isA<FormatException>()),
      );

      // Encrypted ZIP container
      final encryptedArchive = Archive()
        ..addFile(ArchiveFile('EncryptedPackage', 4, [1, 2, 3, 4]));
      expect(
        () => service.inspectDocx(
          Uint8List.fromList(ZipEncoder().encode(encryptedArchive)),
        ),
        throwsA(isA<FormatException>()),
      );

      // ZIP missing word/document.xml
      final noDocArchive = Archive()
        ..addFile(ArchiveFile('hello.txt', 2, [65, 66]));
      expect(
        () => service.inspectDocx(
          Uint8List.fromList(ZipEncoder().encode(noDocArchive)),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('supports cancellation without saving output file', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Cancel test</w:t></w:r></w:p>',
      );
      final token = WordToPdfCancellationToken()..cancel();

      await expectLater(
        () => service.convertToPdf(
          docx: PickedDocxData(
            name: 'cancel.docx',
            bytes: docxBytes,
            sizeBytes: docxBytes.length,
          ),
          cancellationToken: token,
        ),
        throwsA(isA<WordToPdfCancelledException>()),
      );

      expect(tempDir.listSync(), isEmpty);
    });

    test('Gotenberg engine requires consent and converts without daily limit', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Gotenberg test</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'tugas.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      await expectLater(
        () => service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.gotenberg,
          cloudConsentGranted: false,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(fakeGotenbergClient.callCount, 0);

      for (int i = 0; i < 5; i++) {
        final result = await service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.gotenberg,
          cloudConsentGranted: true,
        );
        expect(result.engineUsed, WordToPdfEngine.gotenberg);
        expect(result.usedCloud, isTrue);
      }
      expect(fakeGotenbergClient.callCount, 5);
      expect(fakeGotenbergClient.lastBaseUrl, 'https://gotenberg.example.test');
      expect(preferences.defaultApiUsedToday, 0);
    });

    test('ConvertAPI default key enforces 3x/day limit and resets next day', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Cloud HD quota test</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'proposal.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      // Consent enforced
      await expectLater(
        () => service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.cloud,
          cloudConsentGranted: false,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(fakeConvertApiClient.callCount, 0);

      // 3 conversions succeed
      for (int i = 1; i <= 3; i++) {
        final result = await service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.cloud,
          cloudConsentGranted: true,
        );
        expect(result.usedCloud, isTrue);
        expect(result.usedPersonalApiKey, isFalse);
        expect(preferences.defaultApiUsedToday, i);
        expect(preferences.defaultApiRemainingToday, 3 - i);
      }
      expect(fakeConvertApiClient.callCount, 3);
      expect(preferences.isDefaultApiDailyLimitReached, isTrue);

      // 4th conversion on same day is blocked before hitting network
      await expectLater(
        () => service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.cloud,
          cloudConsentGranted: true,
        ),
        throwsA(
          isA<ConvertApiException>()
              .having((e) => e.isDailyLimitReached, 'isDailyLimitReached', true),
        ),
      );
      expect(fakeConvertApiClient.callCount, 3);

      // Next day resets quota automatically
      fakeNow = DateTime(2026, 12, 30, 8, 0);
      expect(preferences.defaultApiRemainingToday, 3);
      expect(preferences.isDefaultApiDailyLimitReached, isFalse);

      await service.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.cloud,
        cloudConsentGranted: true,
      );
      expect(fakeConvertApiClient.callCount, 4);
      expect(preferences.defaultApiUsedToday, 1);
    });

    test('Personal ConvertAPI token in preferences bypasses 3x/day limit and uses user token', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>BYOK test</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'skripsi.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      // Exhaust default quota first
      for (int i = 0; i < 3; i++) {
        await service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.cloud,
          cloudConsentGranted: true,
        );
      }
      expect(preferences.isDefaultApiDailyLimitReached, isTrue);

      // User adds personal ConvertAPI token in Settings
      await preferences.setCustomConvertApiToken('user-personal-key-9999');
      expect(preferences.hasCustomConvertApiToken, isTrue);
      expect(preferences.isDefaultApiDailyLimitReached, isFalse);

      final result = await service.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.cloud,
        cloudConsentGranted: true,
      );
      expect(result.usedPersonalApiKey, isTrue);
      expect(fakeConvertApiClient.lastToken, 'user-personal-key-9999');
      expect(fakeConvertApiClient.lastProxyBaseUrl, isNull);
      expect(preferences.defaultApiUsedToday, 3); // unchanged!

      // Clearing personal token reverts to default API (still exhausted today)
      await preferences.clearCustomConvertApiToken();
      expect(preferences.hasCustomConvertApiToken, isFalse);
      expect(preferences.isDefaultApiDailyLimitReached, isTrue);
    });

    test('Failed ConvertAPI call does not consume default daily quota', () async {
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Error test</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'error.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      fakeConvertApiClient.errorToThrow = const ConvertApiException(
        'Tidak ada koneksi internet.',
      );

      await expectLater(
        () => service.convertToPdf(
          docx: picked,
          engine: WordToPdfEngine.cloud,
          cloudConsentGranted: true,
        ),
        throwsA(isA<ConvertApiException>()),
      );
      expect(preferences.defaultApiUsedToday, 0);
    });

    test('Proxy mode sends ConvertAPI default calls via proxy without client token', () async {
      final proxyService = WordToPdfService(
        fileService: fakeFileService,
        convertApiClient: fakeConvertApiClient,
        gotenbergClient: fakeGotenbergClient,
        preferences: preferences,
        defaultProxyUrlOverride: 'https://proxy.privytools.test',
      );
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Proxy test</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'proxy_doc.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      fakeConvertApiClient.simulatedServerQuotaUsed = 2;
      await proxyService.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.cloud,
        cloudConsentGranted: true,
      );
      expect(fakeConvertApiClient.lastProxyBaseUrl, 'https://proxy.privytools.test');
      expect(fakeConvertApiClient.lastToken, isEmpty);
      expect(preferences.defaultApiUsedToday, 2);
      expect(preferences.defaultApiRemainingToday, 1);

      await proxyService.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.gotenberg,
        cloudConsentGranted: true,
      );
      expect(fakeGotenbergClient.lastBaseUrl, 'https://proxy.privytools.test');
      expect(fakeGotenbergClient.lastUseProxyRoute, isTrue);

      // Cloudflare Worker URL automatically hides Gotenberg
      final cfService = WordToPdfService(
        fileService: fakeFileService,
        convertApiClient: fakeConvertApiClient,
        gotenbergClient: fakeGotenbergClient,
        preferences: preferences,
        defaultProxyUrlOverride: 'https://privytools-pdf.satriya.workers.dev',
      );
      expect(cfService.hasGotenbergConfigured, isFalse);
      expect(cfService.hasDefaultConvertApiConfigured, isTrue);
    });

    test('DocxHtmlBuilder preserves merged tables (colspan/rowspan), shading, images, and Unicode', () {
      final docxBytes = _buildDocxArchive(
        relsXml:
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/logo.png"/>'
            '</Relationships>',
        extraEntries: {'word/media/logo.png': _validPngBytes},
        documentBodyXml:
            '<w:p><w:r><w:t>Laporan — “PrivyTools” ✓</w:t></w:r></w:p>'
            '<w:tbl>'
            '<w:tr>'
            '<w:tc><w:tcPr><w:gridSpan w:val="2"/><w:shd w:fill="E2E8F0"/></w:tcPr>'
            '<w:p><w:r><w:t>Header Gabung</w:t></w:r></w:p></w:tc>'
            '</w:tr>'
            '<w:tr>'
            '<w:tc><w:tcPr><w:vMerge w:val="restart"/></w:tcPr>'
            '<w:p><w:r><w:t>Vertikal</w:t></w:r></w:p></w:tc>'
            '<w:tc><w:p><w:r><w:t>Baris 1</w:t></w:r></w:p></w:tc>'
            '</w:tr>'
            '<w:tr>'
            '<w:tc><w:tcPr><w:vMerge/></w:tcPr><w:p/></w:tc>'
            '<w:tc><w:p><w:r><w:t>Baris 2</w:t></w:r></w:p></w:tc>'
            '</w:tr>'
            '</w:tbl>'
            '<w:p><w:r><w:drawing><wp:inline><wp:extent cx="635000" cy="635000"/>'
            '<a:graphic><a:graphicData><pic:pic><pic:blipFill>'
            '<a:blip r:embed="rId1"/>'
            '</pic:blipFill></pic:pic></a:graphicData></a:graphic>'
            '</wp:inline></w:drawing></w:r></w:p>',
      );

      final htmlDoc = DocxHtmlBuilder.build(
        docxBytes: docxBytes,
        fallbackPageWidthPt: 595.28,
        fallbackPageHeightPt: 841.89,
      );

      expect(htmlDoc.tableCount, 1);
      expect(htmlDoc.renderedImageCount, 1);
      expect(htmlDoc.html, contains('colspan="2"'));
      expect(htmlDoc.html, contains('rowspan="2"'));
      expect(htmlDoc.html, contains('background-color:#E2E8F0'));
      expect(htmlDoc.html, contains('data:image/png;base64,'));
      expect(htmlDoc.html, contains('Laporan — “PrivyTools” ✓'));
    });

    test('Local engine uses Android WebView HtmlToPdfRenderer when available', () async {
      final fakeRenderer = _FakeHtmlToPdfRenderer()
        ..responsePdfBytes = Uint8List.fromList(
          utf8.encode('%PDF-1.4\n/Type /Page\n/Type /Page\n%%EOF'),
        );
      final webViewService = WordToPdfService(
        fileService: fakeFileService,
        convertApiClient: fakeConvertApiClient,
        gotenbergClient: fakeGotenbergClient,
        preferences: preferences,
        htmlToPdfRenderer: fakeRenderer,
      );
      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Android WebView PDF</w:t></w:r></w:p>',
      );
      final picked = PickedDocxData(
        name: 'webview_doc.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      final result = await webViewService.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.local,
      );

      expect(fakeRenderer.callCount, 1);
      expect(fakeRenderer.lastHtml, contains('Android WebView PDF'));
      expect(result.engineUsed, WordToPdfEngine.local);
      expect(result.pageCount, 2);
      expect(utf8.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('Phase 3 Widget Flows', () {
    testWidgets('WordToPdfScreen handles invalid file, local conversion, output actions, and compact layout',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Widget test body</w:t></w:r></w:p>',
      );

      final widgetFileService = _FakeDocxFileService(
        tempDir: tempDir,
        useMemoryOnly: true,
      );
      final widgetService = WordToPdfService(
        fileService: widgetFileService,
        convertApiClient: fakeConvertApiClient,
        gotenbergClient: fakeGotenbergClient,
        preferences: preferences,
        defaultConvertApiTokenOverride: 'owner-test-token-1234',
        defaultGotenbergUrlOverride: 'https://gotenberg.example.test',
      );

      var failFirst = true;
      widgetFileService.onPickDocx = () async {
        if (failFirst) {
          failFirst = false;
          throw const FormatException('Legacy .doc format is not supported.');
        }
        return PickedDocxData(
          name: 'report.docx',
          bytes: docxBytes,
          sizeBytes: docxBytes.length,
        );
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WordToPdfScreen(
            fileService: widgetFileService,
            wordToPdfService: widgetService,
            preferences: preferences,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Select a DOCX document to convert'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // First pick fails with FormatException
      await tester.ensureVisible(find.text('Select DOCX File'));
      await tester.tap(find.text('Select DOCX File'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('Legacy .doc format is not supported.'),
      );
      expect(find.text('Legacy .doc format is not supported.'), findsOneWidget);

      // Second pick succeeds
      await tester.ensureVisible(find.text('Select DOCX File'));
      await tester.tap(find.text('Select DOCX File'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('report.docx'));
      expect(find.text('report.docx'), findsOneWidget);
      expect(find.text('1 paragraphs'), findsOneWidget);

      // Switch to Lokal (Offline)
      await tester.ensureVisible(find.text('Lokal (Offline)'));
      await tester.tap(find.text('Lokal (Offline)'));
      await tester.pumpAndSettle();

      // Convert locally
      await tester.ensureVisible(find.text('Convert to PDF'));
      await tester.tap(find.text('Convert to PDF'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('PDF Ready'));
      expect(find.text('PDF Ready'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Open'));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(widgetFileService.openedOutput, isNotNull);

      await tester.ensureVisible(find.text('Share'));
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(widgetFileService.sharedOutput, isNotNull);

      await tester.ensureVisible(find.text('Save Copy'));
      await tester.tap(find.text('Save Copy'));
      await tester.pumpAndSettle();
      expect(widgetFileService.exportedFileName, startsWith('report_pdf_'));
    });

    testWidgets('WordToPdfScreen supports Gotenberg and ConvertAPI with consent & daily quota display',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final docxBytes = _buildDocxArchive(
        documentBodyXml: '<w:p><w:r><w:t>Hybrid widget test</w:t></w:r></w:p>',
      );
      final widgetFileService = _FakeDocxFileService(
        tempDir: tempDir,
        useMemoryOnly: true,
      )..onPickDocx = () async => PickedDocxData(
            name: 'contract.docx',
            bytes: docxBytes,
            sizeBytes: docxBytes.length,
          );
      final widgetApiClient = _FakeConvertApiClient();
      final widgetGotenbergClient = _FakeGotenbergClient();
      final widgetService = WordToPdfService(
        fileService: widgetFileService,
        convertApiClient: widgetApiClient,
        gotenbergClient: widgetGotenbergClient,
        preferences: preferences,
        defaultConvertApiTokenOverride: 'owner-test-token-1234',
        defaultGotenbergUrlOverride: 'https://gotenberg.example.test',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WordToPdfScreen(
            fileService: widgetFileService,
            wordToPdfService: widgetService,
            preferences: preferences,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Select DOCX File'));
      await tester.tap(find.text('Select DOCX File'));
      await tester.pumpAndSettle();

      // Default mode when Gotenberg is configured is Standar HD (Gotenberg)
      await tester.ensureVisible(find.text('Convert to PDF'));
      await tester.tap(find.text('Convert to PDF'));
      await tester.pumpAndSettle();

      expect(find.text('Persetujuan Upload Gotenberg'), findsOneWidget);
      await tester.tap(find.text('Setuju & Konversi'));
      await tester.pumpAndSettle();
      expect(widgetGotenbergClient.callCount, 1);

      // Switch to Ultra HD (ConvertAPI)
      await tester.ensureVisible(find.text('Ultra HD (ConvertAPI)'));
      await tester.tap(find.text('Ultra HD (ConvertAPI)'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Convert to PDF'));
      await tester.tap(find.text('Convert to PDF'));
      await tester.pumpAndSettle();

      expect(find.text('Persetujuan Upload ConvertAPI'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(widgetApiClient.callCount, 0);

      await tester.ensureVisible(find.text('Convert to PDF'));
      await tester.tap(find.text('Convert to PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Setuju & Konversi'));
      await tester.pumpAndSettle();

      expect(widgetApiClient.callCount, 1);
      expect(preferences.defaultApiRemainingToday, 2);
      await tester.ensureVisible(find.text('PDF Ready'));
      expect(find.text('PDF Ready'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsScreen saves and resets personal ConvertAPI token',
        (WidgetTester tester) async {
      final themeController = ThemeController();
      await themeController.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: SettingsScreen(
            themeController: themeController,
            wordToPdfPreferences: preferences,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Word to PDF — API ConvertAPI (Opsional)'), findsOneWidget);
      expect(find.textContaining('URL Server Gotenberg'), findsNothing);
      expect(
        find.textContaining('API Default PrivyTools'),
        findsOneWidget,
      );

      final tokenField = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.labelText == 'API Token ConvertAPI Pribadi (Opsional)',
      );
      await tester.ensureVisible(tokenField);
      await tester.enterText(tokenField, 'my-personal-convertapi-token-888');
      await tester.ensureVisible(find.text('Simpan API Token'));
      await tester.tap(find.text('Simpan API Token'));
      await tester.pumpAndSettle();

      expect(preferences.hasCustomConvertApiToken, isTrue);
      expect(
        preferences.customConvertApiToken,
        'my-personal-convertapi-token-888',
      );
      expect(find.textContaining('API Pribadi Anda'), findsOneWidget);

      await tester.ensureVisible(find.text('Pakai Default'));
      await tester.tap(find.text('Pakai Default'));
      await tester.pumpAndSettle();

      expect(preferences.hasCustomConvertApiToken, isFalse);
      expect(tester.takeException(), isNull);
    });
  });
}
