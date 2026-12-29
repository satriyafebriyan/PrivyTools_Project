import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:privytools/core/services/local_file_service.dart';
import 'package:privytools/core/theme/app_theme.dart';
import 'package:privytools/features/background_remover/background_remover_screen.dart';
import 'package:privytools/features/background_remover/background_remover_service.dart';
import 'package:privytools/features/background_remover/bg_cloud_client.dart';
import 'package:privytools/features/background_remover/mlkit_segmenter.dart';
import 'package:privytools/features/compressor/compressor_service.dart';
import 'package:privytools/features/image_to_pdf/image_to_pdf_service.dart';
import 'package:privytools/features/word_to_pdf/convertapi_client.dart';
import 'package:privytools/features/word_to_pdf/gotenberg_client.dart';
import 'package:privytools/features/word_to_pdf/word_to_pdf_preferences.dart';
import 'package:privytools/features/word_to_pdf/word_to_pdf_service.dart';

class _TestFileService implements LocalFileService {
  _TestFileService(this.tempDir, {this.useMemoryOnly = false});

  final Directory tempDir;
  final bool useMemoryOnly;
  final List<PickedImageData> imageQueue = [];

  @override
  Future<PickedImageData?> pickSingleImage() async =>
      imageQueue.isEmpty ? null : imageQueue.removeAt(0);

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async =>
      const ImagePickBatchResult(picked: [], skippedNames: [], wasCancelled: true);

  @override
  Future<PickedDocxData?> pickSingleDocx() async => null;

  @override
  Future<({int width, int height})?> readImageDimensions(Uint8List bytes) async {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    return (width: decoded.width, height: decoded.height);
  }

  @override
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    if (useMemoryOnly) {
      final path = '${tempDir.path}/$subfolder/$fileName';
      return SavedOutputFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        locationLabel: path,
        localPath: path,
      );
    }
    final dir = Directory('${tempDir.path}/$subfolder');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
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
  Future<bool> exportCopy(SavedOutputFile output) async => true;

  @override
  Future<FileOpenOutcome> openOutput(SavedOutputFile output) async =>
      const FileOpenOutcome(FileOpenStatus.success);

  @override
  Future<void> shareOutput(SavedOutputFile output) async {}

  @override
  Future<void> clearTemporaryFiles() async {}
}

class _DartImageEncoder implements ImageEncoder {
  @override
  Future<Uint8List> encode({
    required Uint8List sourceBytes,
    required int quality,
    required int minWidth,
    required int minHeight,
    required String formatExtension,
  }) async {
    final decoded = img.decodeImage(sourceBytes)!;
    final resized = (decoded.width > minWidth || decoded.height > minHeight)
        ? img.copyResize(decoded, width: minWidth, height: minHeight)
        : decoded;
    if (formatExtension == 'png') {
      return Uint8List.fromList(img.encodePng(resized));
    }
    return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
  }
}

class _StubBgCloudClient implements BgCloudClient {
  @override
  Future<Uint8List> removeBackground({
    required Uint8List imageBytes,
    required String fileName,
    required String apiKey,
    bool Function()? isCancelled,
  }) async =>
      imageBytes;
}

class _StubMlKitClient implements MlKitSegmenterClient {
  @override
  Future<Uint8List> segmentPerson(Uint8List imageBytes) async => imageBytes;
}

class _StubConvertApiClient implements ConvertApiClient {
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
  }) async =>
      Uint8List.fromList(utf8.encode('%PDF-1.4\n/Type /Page\n%%EOF'));
}

class _StubGotenbergClient implements GotenbergClient {
  @override
  Future<Uint8List> convertDocxToPdf({
    required Uint8List docxBytes,
    required String fileName,
    required String baseUrl,
    bool useProxyRoute = false,
    String? proxyAppKey,
    String? deviceId,
    bool Function()? isCancelled,
  }) async =>
      Uint8List.fromList(utf8.encode('%PDF-1.4\n/Type /Page\n%%EOF'));
}

Uint8List _createPortraitSubjectPng({int width = 48, int height = 64}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  // White studio backdrop
  img.fill(image, color: img.ColorRgba8(248, 250, 252, 255));
  // Draw dark navy "person" silhouette (head + shoulders)
  for (int y = 14; y < 32; y++) {
    for (int x = 16; x < 32; x++) {
      image.setPixelRgba(x, y, 45, 55, 72, 255);
    }
  }
  for (int y = 32; y < 58; y++) {
    for (int x = 10; x < 38; x++) {
      image.setPixelRgba(x, y, 30, 41, 59, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _createDetailedJpg({int width = 160, int height = 160}) {
  final image = img.Image(width: width, height: height);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      image.setPixelRgb(
        x,
        y,
        (x * 7 + y * 3) % 256,
        (x * 5 + y * 11) % 256,
        (x * 13 + y * 2) % 256,
      );
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 100));
}

Uint8List _createSimpleDocx() {
  final archive = Archive();
  void add(String path, String text) {
    final b = utf8.encode(text);
    archive.addFile(ArchiveFile(path, b.length, b));
  }

  add(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '</Types>',
  );
  add(
    'word/document.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
    '<w:body><w:p><w:r><w:t>PrivyTools All-4-Tools Verification</w:t></w:r></w:p></w:body>'
    '</w:document>',
  );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _TestFileService fileService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('privytools_all4_test_');
    fileService = _TestFileService(tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('All 4 Tools Output Quality Verification', () {
    test('Menu 1 — Image Compressor produces smaller valid JPG meeting target size',
        () async {
      final jpgBytes = _createDetailedJpg();
      final source = PickedImageData(
        name: 'camera_photo.jpg',
        bytes: jpgBytes,
        extension: 'jpg',
        sizeBytes: jpgBytes.length,
        width: 160,
        height: 160,
      );

      final compressor = ImageCompressorService(
        fileService: fileService,
        encoder: _DartImageEncoder(),
      );

      final targetBytes = (jpgBytes.length * 0.6).round();
      final result = await compressor.compress(
        CompressionRequest(
          source: source,
          quality: 85,
          targetBytes: targetBytes,
          outputFormat: CompressionOutputFormat.jpeg,
        ),
      );

      expect(result.compressedBytes, lessThan(result.originalBytes));
      expect(result.targetMet, isTrue);
      final decoded = img.decodeImage(result.outputBytes);
      expect(decoded, isNotNull);
      expect(File(result.outputFile.localPath!).existsSync(), isTrue);
    });

    test('Menu 2 — Image to PDF merges JPG, PNG, and non-native formats cleanly',
        () async {
      final jpgBytes = _createDetailedJpg(width: 60, height: 80);
      final pngBytes = _createPortraitSubjectPng(width: 48, height: 64);
      final bmpImage = img.Image(width: 40, height: 40);
      img.fill(bmpImage, color: img.ColorRgb8(20, 184, 166));
      final bmpBytes = Uint8List.fromList(img.encodeBmp(bmpImage));

      final pdfService = ImageToPdfService(fileService: fileService);
      final result = await pdfService.createPdf(
        images: [
          PickedImageData(
            name: 'page1.jpg',
            bytes: jpgBytes,
            extension: 'jpg',
            sizeBytes: jpgBytes.length,
            width: 60,
            height: 80,
          ),
          PickedImageData(
            name: 'page2.png',
            bytes: pngBytes,
            extension: 'png',
            sizeBytes: pngBytes.length,
            width: 48,
            height: 64,
          ),
          // Tests fallback normalization pipeline (same path used for WebP)
          PickedImageData(
            name: 'page3.webp',
            bytes: bmpBytes,
            extension: 'webp',
            sizeBytes: bmpBytes.length,
            width: 40,
            height: 40,
          ),
        ],
        pagePreset: PdfPagePreset.fitImage,
        marginPreset: PdfMarginPreset.standard,
      );

      expect(result.pageCount, 3);
      expect(utf8.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
      expect(File(result.outputFile.localPath!).existsSync(), isTrue);
    });

    test('Menu 3 — Background Remover accurately removes bg and replaces with Red, Blue, White, and Custom Image',
        () async {
      final portraitBytes = _createPortraitSubjectPng(width: 48, height: 64);
      final source = PickedImageData(
        name: 'pas_foto.png',
        bytes: portraitBytes,
        extension: 'png',
        sizeBytes: portraitBytes.length,
        width: 48,
        height: 64,
      );

      final remover = BackgroundRemoverService(
        fileService: fileService,
        cloudClient: _StubBgCloudClient(),
        mlKitClient: _StubMlKitClient(),
      );

      // 1. Remove background
      final cutout = await remover.removeBackground(
        source: source,
        engine: BgRemovalEngine.local,
        localSensitivity: 48,
      );
      final cutoutImg = img.decodePng(cutout.cutoutPngBytes)!;
      expect(cutoutImg.width, 48);
      expect(cutoutImg.height, 64);
      expect(cutoutImg.getPixel(0, 0).a, 0); // top-left background transparent
      expect(cutoutImg.getPixel(47, 0).a, 0); // top-right transparent
      expect(cutoutImg.getPixel(24, 22).a, 255); // head subject opaque
      expect(cutoutImg.getPixel(24, 45).a, 255); // torso subject opaque

      // 2. Replace with Pas Foto Merah (#DC2626)
      final redResult = await remover.composeAndSave(
        cutout: cutout,
        mode: BgReplacementMode.solidColor,
        solidColor: const Color(0xFFDC2626),
      );
      final redImg = img.decodePng(redResult.outputBytes)!;
      final redBgPx = redImg.getPixel(2, 2);
      expect(redBgPx.r, 220);
      expect(redBgPx.g, 38);
      expect(redBgPx.b, 38);
      expect(redBgPx.a, 255);
      // Subject core untouched
      expect(redImg.getPixel(24, 22).r, closeTo(45, 2));

      // 3. Replace with Pas Foto Biru (#2563EB)
      final blueResult = await remover.composeAndSave(
        cutout: cutout,
        mode: BgReplacementMode.solidColor,
        solidColor: const Color(0xFF2563EB),
      );
      final blueImg = img.decodePng(blueResult.outputBytes)!;
      final blueBgPx = blueImg.getPixel(45, 2);
      expect(blueBgPx.r, 37);
      expect(blueBgPx.g, 99);
      expect(blueBgPx.b, 235);
      expect(blueBgPx.a, 255);

      // 4. Replace with Custom Landscape Background Image (cover-crop test)
      final bgImage = img.Image(width: 120, height: 60, numChannels: 4);
      img.fill(bgImage, color: img.ColorRgba8(22, 163, 74, 255)); // Green studio
      final bgPng = Uint8List.fromList(img.encodePng(bgImage));

      final customBgResult = await remover.composeAndSave(
        cutout: cutout,
        mode: BgReplacementMode.image,
        backgroundImage: PickedImageData(
          name: 'green_backdrop.png',
          bytes: bgPng,
          extension: 'png',
          sizeBytes: bgPng.length,
          width: 120,
          height: 60,
        ),
      );
      final customImg = img.decodePng(customBgResult.outputBytes)!;
      expect(customImg.width, 48);
      expect(customImg.height, 64);
      expect(customImg.getPixel(2, 2).g, greaterThan(150)); // Green bg visible
      expect(customImg.getPixel(24, 45).r, closeTo(30, 3)); // Subject kept
    });

    testWidgets('Menu 3 UI — BackgroundRemoverScreen preview & color/split controls render cleanly',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final widgetFileService = _TestFileService(tempDir, useMemoryOnly: true);
      final portraitBytes = _createPortraitSubjectPng();
      widgetFileService.imageQueue.add(
        PickedImageData(
          name: 'pas_foto.png',
          bytes: portraitBytes,
          extension: 'png',
          sizeBytes: portraitBytes.length,
          width: 48,
          height: 64,
        ),
      );

      final remover = BackgroundRemoverService(
        fileService: widgetFileService,
        cloudClient: _StubBgCloudClient(),
        mlKitClient: _StubMlKitClient(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: BackgroundRemoverScreen(
            fileService: widgetFileService,
            removerService: remover,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pilih Gambar'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Lokal Warna (Polos • Offline)'));
      await tester.tap(find.text('Lokal Warna (Polos • Offline)'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Hapus Background'));
      await tester.tap(find.text('Hapus Background'));
      await tester.pumpAndSettle();

      // Test split compare mode
      await tester.ensureVisible(find.text('Bandingkan'));
      await tester.tap(find.text('Bandingkan'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Test solid color replacement (Biru -> Merah)
      await tester.ensureVisible(find.text('Warna Solid'));
      await tester.tap(find.text('Warna Solid'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Merah'));
      await tester.tap(find.text('Merah'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan Hasil PNG'));
      await tester.tap(find.text('Simpan Hasil PNG'));
      await tester.pumpAndSettle();

      expect(find.text('Gambar Tersimpan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Menu 4 — Word to PDF works across Gotenberg, ConvertAPI (3x/day), and Local Offline',
        () async {
      final prefs = WordToPdfPreferences();
      await prefs.load(force: true);
      final wordService = WordToPdfService(
        fileService: fileService,
        convertApiClient: _StubConvertApiClient(),
        gotenbergClient: _StubGotenbergClient(),
        preferences: prefs,
        defaultConvertApiTokenOverride: 'dev-token-123456',
        defaultGotenbergUrlOverride: 'https://gotenberg.example.test',
      );

      final docxBytes = _createSimpleDocx();
      final picked = PickedDocxData(
        name: 'dokumen_kuliah.docx',
        bytes: docxBytes,
        sizeBytes: docxBytes.length,
      );

      final gotenbergRes = await wordService.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.gotenberg,
        cloudConsentGranted: true,
      );
      expect(gotenbergRes.engineUsed, WordToPdfEngine.gotenberg);
      expect(utf8.decode(gotenbergRes.outputBytes.sublist(0, 5)), '%PDF-');

      final convertApiRes = await wordService.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.cloud,
        cloudConsentGranted: true,
      );
      expect(convertApiRes.engineUsed, WordToPdfEngine.cloud);
      expect(prefs.defaultApiRemainingToday, 2);

      final localRes = await wordService.convertToPdf(
        docx: picked,
        engine: WordToPdfEngine.local,
      );
      expect(localRes.engineUsed, WordToPdfEngine.local);
      expect(utf8.decode(localRes.outputBytes.sublist(0, 5)), '%PDF-');
    });
  });
}
