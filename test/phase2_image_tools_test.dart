import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:privytools/core/services/local_file_service.dart';
import 'package:privytools/core/theme/app_theme.dart';
import 'package:privytools/core/utils/file_formatters.dart';
import 'package:privytools/features/compressor/compressor_screen.dart';
import 'package:privytools/features/compressor/compressor_service.dart';
import 'package:privytools/features/image_to_pdf/image_to_pdf_screen.dart';
import 'package:privytools/features/image_to_pdf/image_to_pdf_service.dart';

/// Minimal valid 1x1 PNG bytes for instant synchronous use inside widget tests.
final Uint8List _validPngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x60, 0x60, 0x60,
  0x00, 0x00, 0x00, 0x05, 0x00, 0x01, 0xA5, 0xF6, 0x45, 0x40, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Minimal valid 1x1 JPEG bytes for real decoder and PDF tests.
final Uint8List _validJpgBytes = Uint8List.fromList([
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
  0x01, 0x01, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00, 0xFF, 0xDB, 0x00, 0x43,
  0x00, 0x03, 0x02, 0x02, 0x02, 0x02, 0x02, 0x03, 0x02, 0x02, 0x02, 0x03,
  0x03, 0x03, 0x03, 0x04, 0x06, 0x04, 0x04, 0x04, 0x04, 0x04, 0x08, 0x06,
  0x06, 0x05, 0x06, 0x09, 0x08, 0x0A, 0x0A, 0x09, 0x08, 0x09, 0x09, 0x0A,
  0x0C, 0x0F, 0x0C, 0x0A, 0x0B, 0x0E, 0x0B, 0x09, 0x09, 0x0D, 0x11, 0x0D,
  0x0E, 0x0F, 0x10, 0x10, 0x11, 0x10, 0x0A, 0x0C, 0x12, 0x13, 0x12, 0x10,
  0x13, 0x0F, 0x10, 0x10, 0x10, 0xFF, 0xC0, 0x00, 0x0B, 0x08, 0x00, 0x01,
  0x00, 0x01, 0x01, 0x01, 0x11, 0x00, 0xFF, 0xC4, 0x00, 0x14, 0x00, 0x01,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x09, 0xFF, 0xC4, 0x00, 0x14, 0x10, 0x01, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F, 0x00,
  0xD2, 0xCF, 0x20, 0xFF, 0xD9,
]);

/// Generates a real valid PNG of [width]x[height] using dart:ui.
Future<Uint8List> _createValidPngBytes({
  int width = 20,
  int height = 20,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF7C4DFF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return byteData!.buffer.asUint8List();
}

class _FakeLocalFileService implements LocalFileService {
  _FakeLocalFileService({required this.tempDir});

  final Directory tempDir;

  Future<PickedImageData?> Function()? onPickSingle;
  Future<ImagePickBatchResult> Function()? onPickMultiple;
  Future<PickedDocxData?> Function()? onPickDocx;
  bool failWrite = false;
  SavedOutputFile? openedOutput;
  SavedOutputFile? sharedOutput;
  String? exportedFileName;

  @override
  Future<PickedImageData?> pickSingleImage() async {
    if (onPickSingle != null) return onPickSingle!();
    return null;
  }

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async {
    if (onPickMultiple != null) return onPickMultiple!();
    return const ImagePickBatchResult(
      picked: [],
      skippedNames: [],
      wasCancelled: true,
    );
  }

  @override
  Future<PickedDocxData?> pickSingleDocx() async {
    if (onPickDocx != null) return onPickDocx!();
    return null;
  }

  @override
  Future<({int width, int height})?> readImageDimensions(
    Uint8List bytes,
  ) async {
    // Parse PNG IHDR synchronously so FakeAsync widget tests never wait on
    // native engine image-descriptor threads; fallback to 1x1 for other fixtures.
    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      final bd = ByteData.sublistView(bytes);
      return (
        width: bd.getUint32(16),
        height: bd.getUint32(20),
      );
    }
    return (width: 1, height: 1);
  }

  @override
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    if (failWrite) {
      throw const FileSystemException('Simulated storage write failure');
    }
    final dir = Directory('${tempDir.path}${Platform.pathSeparator}$subfolder');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    file.writeAsBytesSync(bytes, flush: true);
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

class _StubImageEncoder implements ImageEncoder {
  _StubImageEncoder({
    required this.pngBytes,
    this.sizeForPass,
  });

  final Uint8List pngBytes;
  final int Function(int quality, int minWidth)? sizeForPass;
  int callCount = 0;

  @override
  Future<Uint8List> encode({
    required Uint8List sourceBytes,
    required int quality,
    required int minWidth,
    required int minHeight,
    required String formatExtension,
  }) async {
    callCount++;
    final desiredSize = sizeForPass?.call(quality, minWidth);
    if (desiredSize == null) return pngBytes;

    // Return real PNG bytes padded with trailing comment bytes in tests
    // so Image.memory can still decode cleanly if needed.
    if (desiredSize <= pngBytes.length) return pngBytes;
    final out = Uint8List(desiredSize);
    out.setRange(0, pngBytes.length, pngBytes);
    return out;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeLocalFileService fakeFileService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('privytools_test_');
    fakeFileService = _FakeLocalFileService(tempDir: tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('File formatters', () {
    test('formats bytes and savings clearly', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2.00 KB');
      expect(formatBytes(2 * 1024 * 1024), '2.00 MB');
      expect(formatCompressionDelta(1000, 400), 'Saved 60.0% (600 B)');
      expect(
        sanitizeFileNameStem('My Photo (1)!.JPG'),
        'My_Photo_1',
      );
    });
  });

  group('ImageCompressorService', () {
    test('optimizes quality to reach target size and writes single output file',
        () async {
      final png = _validPngBytes;
      final source = PickedImageData(
        name: 'large_photo.jpg',
        bytes: Uint8List(2500),
        extension: 'jpg',
        sizeBytes: 2500,
        width: 800,
        height: 600,
      );

      final encoder = _StubImageEncoder(
        pngBytes: png,
        sizeForPass: (quality, minWidth) => quality * 25 + png.length,
      );
      final service = ImageCompressorService(
        fileService: fakeFileService,
        encoder: encoder,
      );

      final result = await service.compress(
        CompressionRequest(
          source: source,
          quality: 85,
          targetBytes: 1500,
          outputFormat: CompressionOutputFormat.jpeg,
        ),
      );

      expect(result.targetMet, isTrue);
      expect(result.compressedBytes <= 1500, isTrue);
      expect(result.outputFile.localPath, isNotNull);
      expect(File(result.outputFile.localPath!).existsSync(), isTrue);
      expect(encoder.callCount > 1, isTrue);
    });

    test('reports honestly when target size cannot be met or PNG is lossless',
        () async {
      final png = _validPngBytes;
      final source = PickedImageData(
        name: 'diagram.png',
        bytes: png,
        extension: 'png',
        sizeBytes: png.length,
        width: 400,
        height: 400,
      );

      final encoder = _StubImageEncoder(
        pngBytes: png,
        sizeForPass: (quality, minWidth) => png.length + 1000,
      );
      final service = ImageCompressorService(
        fileService: fakeFileService,
        encoder: encoder,
      );

      final result = await service.compress(
        CompressionRequest(
          source: source,
          quality: 75,
          targetBytes: 100,
          outputFormat: CompressionOutputFormat.png,
        ),
      );

      expect(result.targetMet, isFalse);
      expect(result.formatLimitationNote, contains('PNG'));
    });

    test('supports cancellation without saving output file', () async {
      final png = _validPngBytes;
      final source = PickedImageData(
        name: 'cancel.jpg',
        bytes: png,
        extension: 'jpg',
        sizeBytes: png.length,
        width: 100,
        height: 100,
      );
      final service = ImageCompressorService(
        fileService: fakeFileService,
        encoder: _StubImageEncoder(pngBytes: png),
      );

      final token = CompressionCancellationToken()..cancel();
      await expectLater(
        service.compress(
          CompressionRequest(source: source, quality: 80),
          cancellationToken: token,
        ),
        throwsA(isA<CompressionCancelledException>()),
      );

      final compressedDir =
          Directory('${tempDir.path}${Platform.pathSeparator}Compressed');
      expect(await compressedDir.exists(), isFalse);
    });

    test('propagates storage failure cleanly', () async {
      final png = _validPngBytes;
      fakeFileService.failWrite = true;
      final source = PickedImageData(
        name: 'fail.jpg',
        bytes: png,
        extension: 'jpg',
        sizeBytes: png.length,
        width: 100,
        height: 100,
      );
      final service = ImageCompressorService(
        fileService: fakeFileService,
        encoder: _StubImageEncoder(pngBytes: png),
      );

      await expectLater(
        service.compress(CompressionRequest(source: source, quality: 80)),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('ImageToPdfService (real PDF generation)', () {
    test('creates valid multipage PDF from JPG and PNG images', () async {
      final pngLarge = await _createValidPngBytes(width: 1200, height: 800);
      final images = [
        PickedImageData(
          name: 'scan_1.jpg',
          bytes: _validJpgBytes,
          extension: 'jpg',
          sizeBytes: _validJpgBytes.length,
          width: 1,
          height: 1,
        ),
        PickedImageData(
          name: 'scan_2.png',
          bytes: pngLarge,
          extension: 'png',
          sizeBytes: pngLarge.length,
          width: 1200,
          height: 800,
        ),
      ];

      final service = ImageToPdfService(fileService: fakeFileService);
      final result = await service.createPdf(
        images: images,
        pagePreset: PdfPagePreset.fitImage,
        marginPreset: PdfMarginPreset.standard,
        customFileName: 'receipts_bundle',
      );

      expect(result.pageCount, 2);
      expect(result.fileName, startsWith('receipts_bundle_pdf_'));
      expect(result.fileName, endsWith('.pdf'));
      expect(result.outputFile.localPath, isNotNull);
      expect(File(result.outputFile.localPath!).existsSync(), isTrue);
      expect(ascii.decode(result.outputBytes.sublist(0, 5)), '%PDF-');
    });

    test('rejects invalid image data with descriptive FormatException',
        () async {
      final service = ImageToPdfService(fileService: fakeFileService);
      final invalid = PickedImageData(
        name: 'corrupt.jpg',
        bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
        extension: 'jpg',
        sizeBytes: 5,
      );

      await expectLater(
        service.createPdf(images: [invalid]),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('corrupt.jpg'),
          ),
        ),
      );
    });

    test('handles cancellation and storage failure safely', () async {
      final service = ImageToPdfService(fileService: fakeFileService);
      final jpg = PickedImageData(
        name: 'one.jpg',
        bytes: _validJpgBytes,
        extension: 'jpg',
        sizeBytes: _validJpgBytes.length,
      );

      final token = ImageToPdfCancellationToken()..cancel();
      await expectLater(
        service.createPdf(images: [jpg], cancellationToken: token),
        throwsA(isA<ImageToPdfCancelledException>()),
      );

      fakeFileService.failWrite = true;
      await expectLater(
        service.createPdf(images: [jpg]),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('Phase 2 Widget Flows', () {
    testWidgets('CompressorScreen handles cancel, invalid file, and compression',
        (WidgetTester tester) async {
      final png = _validPngBytes;
      final largeRaw = Uint8List(3000)
        ..setRange(0, png.length, png);

      final encoder = _StubImageEncoder(pngBytes: png);
      final service = ImageCompressorService(
        fileService: fakeFileService,
        encoder: encoder,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: CompressorScreen(
            fileService: fakeFileService,
            compressorService: service,
          ),
        ),
      );

      // 1. Cancel picking stays cleanly in empty state with no error banner.
      fakeFileService.onPickSingle = () async => null;
      await tester.tap(find.text('Choose Image'));
      await tester.pumpAndSettle();
      expect(find.text('Select an image to compress'), findsOneWidget);
      expect(find.text('Unable to complete action'), findsNothing);

      // 2. Invalid file shows error banner.
      fakeFileService.onPickSingle = () async =>
          throw const FormatException('Unsupported image format "GIF".');
      await tester.tap(find.text('Choose Image'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Unsupported image format'), findsOneWidget);

      // 3. Valid file shows metadata, compresses, and exposes Open/Share/Save Copy.
      fakeFileService.onPickSingle = () async => PickedImageData(
            name: 'holiday.jpg',
            bytes: largeRaw,
            extension: 'jpg',
            sizeBytes: largeRaw.length,
            width: 120,
            height: 90,
          );
      await tester.tap(find.text('Choose Image'));
      await tester.pumpAndSettle();

      expect(find.text('holiday.jpg'), findsOneWidget);
      expect(find.text('Format: JPG'), findsOneWidget);
      expect(find.text('Resolution: 120 × 90 px'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Compress Image Locally'),
        200,
      );
      await tester.tap(find.text('Compress Image Locally'));
      await tester.pumpAndSettle();

      expect(find.text('Compression Result'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Save Copy'), findsOneWidget);
    });

    testWidgets(
        'ImageToPdfScreen handles multi-select, reorder, delete, and PDF export',
        (WidgetTester tester) async {
      final png = _validPngBytes;
      final pdfService = ImageToPdfService(fileService: fakeFileService);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: ImageToPdfScreen(
            fileService: fakeFileService,
            pdfService: pdfService,
          ),
        ),
      );

      // 1. Cancel picking stays in empty state.
      await tester.tap(find.text('Choose Images'));
      await tester.pumpAndSettle();
      expect(find.text('Select one or more images'), findsOneWidget);

      // 2. Pick two valid images + one skipped invalid file.
      fakeFileService.onPickMultiple = () async => ImagePickBatchResult(
            picked: [
              PickedImageData(
                name: 'first.jpg',
                bytes: _validJpgBytes,
                extension: 'jpg',
                sizeBytes: _validJpgBytes.length,
                width: 1,
                height: 1,
              ),
              PickedImageData(
                name: 'second.png',
                bytes: png,
                extension: 'png',
                sizeBytes: png.length,
                width: 100,
                height: 100,
              ),
            ],
            skippedNames: const ['notes.txt'],
            wasCancelled: false,
          );

      await tester.tap(find.text('Choose Images'));
      await tester.pumpAndSettle();

      expect(find.textContaining('notes.txt'), findsOneWidget);
      expect(find.text('Page 1 • first.jpg'), findsOneWidget);
      expect(find.text('Page 2 • second.png'), findsOneWidget);

      // 3. Reorder: move second image up to Page 1.
      final moveUpButtons = find.byTooltip('Move up');
      await tester.tap(moveUpButtons.last);
      await tester.pumpAndSettle();
      expect(find.text('Page 1 • second.png'), findsOneWidget);
      expect(find.text('Page 2 • first.jpg'), findsOneWidget);

      // 4. Remove second image, leaving 1 page.
      final removeButtons = find.byTooltip('Remove image');
      await tester.tap(removeButtons.last);
      await tester.pumpAndSettle();
      expect(find.text('Selected Images (1)'), findsOneWidget);

      // 5. Generate real PDF and verify Open/Share/Save Copy buttons appear.
      await tester.scrollUntilVisible(
        find.text('Create PDF (1 page)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Create PDF (1 page)'));
      await tester.pumpAndSettle();

      expect(find.text('PDF created locally'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Save Copy'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Open'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(fakeFileService.openedOutput, isNotNull);

      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(fakeFileService.sharedOutput, isNotNull);
    });
  });
}
