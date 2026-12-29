import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:privytools/core/services/local_file_service.dart';
import 'package:privytools/core/theme/app_theme.dart';
import 'package:privytools/features/document_scanner/document_scanner_client.dart';
import 'package:privytools/features/document_scanner/document_scanner_screen.dart';
import 'package:privytools/features/document_scanner/document_scanner_service.dart';
import 'package:privytools/features/image_resizer/image_resizer_screen.dart';
import 'package:privytools/features/image_resizer/image_resizer_service.dart';
import 'package:privytools/features/ocr/ocr_recognizer.dart';
import 'package:privytools/features/ocr/ocr_screen.dart';
import 'package:privytools/features/ocr/ocr_service.dart';
import 'package:privytools/features/qr_tools/qr_tools_screen.dart';
import 'package:privytools/features/qr_tools/qr_tools_service.dart';

Uint8List _createSamplePhotoPng({int width = 120, int height = 80}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(245, 247, 250, 255));
  for (int y = 18; y < height - 18; y++) {
    for (int x = 20; x < width - 20; x++) {
      image.setPixelRgba(x, y, 37, 99, 235, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _FakeNewToolsFileService implements LocalFileService {
  _FakeNewToolsFileService(this.tempDir, {this.useMemoryOnly = false});

  final Directory tempDir;
  final bool useMemoryOnly;
  PickedImageData? nextSingleImage;
  List<PickedImageData> nextMultipleImages = [];
  SavedOutputFile? lastSaved;

  @override
  Future<PickedImageData?> pickSingleImage() async => nextSingleImage;

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async =>
      ImagePickBatchResult(
        picked: List.from(nextMultipleImages),
        skippedNames: const [],
        wasCancelled: nextMultipleImages.isEmpty,
      );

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
      final virtual = '${tempDir.path}/$subfolder/$fileName';
      lastSaved = SavedOutputFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        locationLabel: virtual,
        localPath: virtual,
      );
      return lastSaved!;
    }
    final dir = Directory('${tempDir.path}/$subfolder');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    lastSaved = SavedOutputFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      locationLabel: file.path,
      localPath: file.path,
    );
    return lastSaved!;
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

class _FakeOcrClient implements OcrRecognizerClient {
  @override
  Future<RawOcrOutput> recognizeText(Uint8List imageBytes) async =>
      const RawOcrOutput(
        text: 'PrivyTools OCR\nRekayasa Perangkat Lunak',
        blockCount: 1,
        lineCount: 2,
      );
}

class _FakeNativeDocScanner implements NativeDocumentScannerClient {
  @override
  Future<NativeScanPayload> scanDocument({int pageLimit = 10}) async =>
      NativeScanPayload(
        pdfBytes: Uint8List.fromList(utf8.encode('%PDF-1.4\n/Type /Page\n%%EOF')),
        pageImageBytes: [_createSamplePhotoPng(width: 60, height: 80)],
        pageCount: 1,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeNewToolsFileService fileService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('privytools_new4_test_');
    fileService = _FakeNewToolsFileService(tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('4 New Tools Services', () {
    test('ImageResizerService resizes to Pas Foto 3x4 with exact pixel dimensions',
        () async {
      final bytes = _createSamplePhotoPng(width: 120, height: 80);
      final source = PickedImageData(
        name: 'foto_daftar.png',
        bytes: bytes,
        extension: 'png',
        sizeBytes: bytes.length,
        width: 120,
        height: 80,
      );

      final resizer = ImageResizerService(fileService: fileService);
      final result = await resizer.resize(
        source: source,
        targetWidth: 354,
        targetHeight: 472,
        fitMode: ResizeFitMode.coverCrop,
        outputFormat: ResizeOutputFormat.png,
      );

      expect(result.outputWidth, 354);
      expect(result.outputHeight, 472);
      final decoded = img.decodePng(result.outputBytes)!;
      expect(decoded.width, 354);
      expect(decoded.height, 472);
      expect(File(result.outputFile.localPath!).existsSync(), isTrue);
    });

    test('OcrService extracts text and exports UTF-8 .txt file', () async {
      final bytes = _createSamplePhotoPng();
      final source = PickedImageData(
        name: 'materi_kuliah.png',
        bytes: bytes,
        extension: 'png',
        sizeBytes: bytes.length,
        width: 120,
        height: 80,
      );

      final ocr = OcrService(
        fileService: fileService,
        recognizerClient: _FakeOcrClient(),
      );

      final extracted = await ocr.extractText(source);
      expect(extracted.text, contains('PrivyTools OCR'));
      expect(extracted.wordCount, 5);
      expect(extracted.lineCount, 2);

      final savedTxt = await ocr.saveTextFile(
        text: extracted.text,
        sourceName: source.name,
      );
      expect(savedTxt.fileName, endsWith('.txt'));
      expect(utf8.decode(savedTxt.bytes), contains('Rekayasa Perangkat Lunak'));
    });

    test('DocumentScannerService scans via native camera and gallery B&W filter to PDF',
        () async {
      final scanner = DocumentScannerService(
        fileService: fileService,
        nativeScanner: _FakeNativeDocScanner(),
      );

      final nativeRes = await scanner.scanWithNativeCamera(customFileName: 'ktp');
      expect(nativeRes.usedNativeScanner, isTrue);
      expect(nativeRes.pageCount, 1);
      expect(utf8.decode(nativeRes.outputBytes.sublist(0, 5)), '%PDF-');

      final photoBytes = _createSamplePhotoPng(width: 80, height: 100);
      final galleryRes = await scanner.exportGalleryPagesToPdf(
        pages: [
          PickedImageData(
            name: 'ijazah.png',
            bytes: photoBytes,
            extension: 'png',
            sizeBytes: photoBytes.length,
            width: 80,
            height: 100,
          ),
        ],
        filter: DocumentScanFilter.blackAndWhite,
      );
      expect(galleryRes.pageCount, 1);
      expect(utf8.decode(galleryRes.outputBytes.sublist(0, 5)), '%PDF-');
    });

    test('QrToolsService builds/parses Wi-Fi QR and renders valid PNG', () async {
      final wifiPayload = QrToolsService.buildWifiPayload(
        ssid: 'WiFi_Keluarga',
        password: 'rahasia;123',
        security: QrWifiSecurity.wpa,
      );
      expect(wifiPayload, contains('WIFI:T:WPA;'));

      final parsed = QrToolsService.parsePayload(wifiPayload);
      expect(parsed.isWifi, isTrue);
      expect(parsed.wifiSsid, 'WiFi_Keluarga');
      expect(parsed.wifiPassword, 'rahasia;123');

      final qrService = QrToolsService(fileService: fileService);
      final savedQr = await qrService.saveQrPng(
        data: wifiPayload,
        stemName: 'wifi_rumah',
      );
      final decoded = img.decodePng(savedQr.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, greaterThan(200));
    });
  });

  group('4 New Tools Widget Flows', () {
    testWidgets('ImageResizerScreen applies Pas Foto 3x4 preset and saves cleanly',
        (WidgetTester tester) async {
      final memFiles = _FakeNewToolsFileService(tempDir, useMemoryOnly: true)
        ..nextSingleImage = PickedImageData(
          name: 'portrait.png',
          bytes: _createSamplePhotoPng(),
          extension: 'png',
          sizeBytes: 1024,
          width: 120,
          height: 80,
        );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ImageResizerScreen(
            fileService: memFiles,
            resizerService: ImageResizerService(fileService: memFiles),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pilih Foto'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Pas Foto 3×4'));
      await tester.tap(find.text('Pas Foto 3×4'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Ubah Ukuran & Simpan'));
      await tester.tap(find.text('Ubah Ukuran & Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Ukuran Foto Berhasil Diubah'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('OcrScreen extracts text and saves .txt cleanly',
        (WidgetTester tester) async {
      final memFiles = _FakeNewToolsFileService(tempDir, useMemoryOnly: true)
        ..nextSingleImage = PickedImageData(
          name: 'catatan.png',
          bytes: _createSamplePhotoPng(),
          extension: 'png',
          sizeBytes: 1024,
          width: 120,
          height: 80,
        );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: OcrScreen(
            fileService: memFiles,
            ocrService: OcrService(
              fileService: memFiles,
              recognizerClient: _FakeOcrClient(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pilih Foto'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ekstrak Teks (Offline)'));
      await tester.tap(find.text('Ekstrak Teks (Offline)'));
      await tester.pumpAndSettle();

      expect(find.text('Hasil Teks (Dapat Diedit)'), findsOneWidget);
      await tester.ensureVisible(find.text('Simpan .TXT'));
      await tester.tap(find.text('Simpan .TXT'));
      await tester.pumpAndSettle();

      expect(find.text('File Teks Tersimpan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DocumentScannerScreen runs native scan and renders output cleanly',
        (WidgetTester tester) async {
      final memFiles = _FakeNewToolsFileService(tempDir, useMemoryOnly: true);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: DocumentScannerScreen(
            fileService: memFiles,
            scannerService: DocumentScannerService(
              fileService: memFiles,
              nativeScanner: _FakeNativeDocScanner(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Mulai Scan Kamera (Auto Crop)'));
      await tester.tap(find.text('Mulai Scan Kamera (Auto Crop)'));
      await tester.pumpAndSettle();

      expect(find.text('PDF Hasil Scan Siap'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('QrToolsScreen generates Wi-Fi QR and saves PNG cleanly',
        (WidgetTester tester) async {
      final memFiles = _FakeNewToolsFileService(tempDir, useMemoryOnly: true);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: QrToolsScreen(
            fileService: memFiles,
            qrService: QrToolsService(fileService: memFiles),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Wi-Fi'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Nama Wi-Fi (SSID)',
        ),
        'Rumah_Satriya',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan QR sebagai PNG'));
      await tester.tap(find.text('Simpan QR sebagai PNG'));
      await tester.pumpAndSettle();

      expect(find.text('QR PNG Tersimpan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
