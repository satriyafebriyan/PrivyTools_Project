import 'dart:io';
import 'dart:typed_data';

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

Uint8List _createSubjectOnWhitePng({int width = 32, int height = 32}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(255, 255, 255, 255));
  // Draw solid red center object
  for (int y = 8; y < height - 8; y++) {
    for (int x = 8; x < width - 8; x++) {
      image.setPixelRgba(x, y, 220, 38, 38, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _createSolidBluePng({int width = 20, int height = 20}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(37, 99, 235, 255));
  return Uint8List.fromList(img.encodePng(image));
}

class _FakeBgFileService implements LocalFileService {
  _FakeBgFileService({required this.tempDir, this.useMemoryOnly = false});

  final Directory tempDir;
  final bool useMemoryOnly;
  final List<PickedImageData> pickQueue = [];
  SavedOutputFile? openedOutput;
  SavedOutputFile? sharedOutput;
  String? exportedFileName;

  @override
  Future<PickedImageData?> pickSingleImage() async {
    if (pickQueue.isEmpty) return null;
    return pickQueue.removeAt(0);
  }

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async =>
      const ImagePickBatchResult(
        picked: [],
        skippedNames: [],
        wasCancelled: true,
      );

  @override
  Future<PickedDocxData?> pickSingleDocx() async => null;

  @override
  Future<({int width, int height})?> readImageDimensions(
    Uint8List bytes,
  ) async =>
      null;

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

class _FakeBgCloudClient implements BgCloudClient {
  Uint8List? responseBytes;
  Exception? errorToThrow;
  int callCount = 0;

  @override
  Future<Uint8List> removeBackground({
    required Uint8List imageBytes,
    required String fileName,
    required String apiKey,
    bool Function()? isCancelled,
  }) async {
    callCount++;
    if (errorToThrow != null) throw errorToThrow!;
    return responseBytes!;
  }
}

class _FakeMlKitClient implements MlKitSegmenterClient {
  Uint8List? responseBytes;
  int callCount = 0;

  @override
  Future<Uint8List> segmentPerson(Uint8List imageBytes) async {
    callCount++;
    return responseBytes ?? _createSubjectOnWhitePng();
  }
}

void main() {
  late Directory tempDir;
  late _FakeBgFileService fileService;
  late _FakeBgCloudClient cloudClient;
  late _FakeMlKitClient mlKitClient;
  late BackgroundRemoverService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('privytools_phase4_test_');
    fileService = _FakeBgFileService(tempDir: tempDir);
    cloudClient = _FakeBgCloudClient();
    mlKitClient = _FakeMlKitClient();
    service = BackgroundRemoverService(
      fileService: fileService,
      cloudClient: cloudClient,
      mlKitClient: mlKitClient,
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('BackgroundRemoverService', () {
    test('mlKit engine delegates to MlKitSegmenterClient offline', () async {
      final bytes = _createSubjectOnWhitePng();
      final source = PickedImageData(
        name: 'pasfoto.png',
        bytes: bytes,
        extension: 'png',
        sizeBytes: bytes.length,
        width: 32,
        height: 32,
      );

      final cutout = await service.removeBackground(
        source: source,
        engine: BgRemovalEngine.mlKit,
      );

      expect(mlKitClient.callCount, 1);
      expect(cutout.engine, BgRemovalEngine.mlKit);
    });

    test('local engine removes border background and keeps center subject',
        () async {
      final bytes = _createSubjectOnWhitePng();
      final source = PickedImageData(
        name: 'subject.png',
        bytes: bytes,
        extension: 'png',
        sizeBytes: bytes.length,
        width: 32,
        height: 32,
      );

      final cutout = await service.removeBackground(
        source: source,
        engine: BgRemovalEngine.local,
      );

      final decoded = img.decodePng(cutout.cutoutPngBytes)!;
      expect(decoded.getPixel(0, 0).a, 0); // border transparent
      expect(decoded.getPixel(16, 16).a, greaterThan(200)); // center opaque
    });

    test('composites cutout onto solid color shade and custom background image',
        () async {
      final sourceBytes = _createSubjectOnWhitePng();
      final source = PickedImageData(
        name: 'portrait.png',
        bytes: sourceBytes,
        extension: 'png',
        sizeBytes: sourceBytes.length,
        width: 32,
        height: 32,
      );
      final cutout = await service.removeBackground(
        source: source,
        engine: BgRemovalEngine.local,
      );

      // Dark blue shade check
      final darkBlue = applyColorShade(const Color(0xFF2563EB), 0.1);
      final lightBlue = applyColorShade(const Color(0xFF2563EB), 0.9);
      expect(
        HSLColor.fromColor(darkBlue).lightness,
        lessThan(HSLColor.fromColor(lightBlue).lightness),
      );

      final solidRes = await service.composeAndSave(
        cutout: cutout,
        mode: BgReplacementMode.solidColor,
        solidColor: darkBlue,
      );
      final solidDecoded = img.decodePng(solidRes.outputBytes)!;
      expect(solidDecoded.getPixel(0, 0).a, 255);
      expect(solidDecoded.getPixel(0, 0).b, greaterThan(solidDecoded.getPixel(0, 0).r));

      // Custom image background
      final bgBytes = _createSolidBluePng(width: 40, height: 20);
      final bgRes = await service.composeAndSave(
        cutout: cutout,
        mode: BgReplacementMode.image,
        backgroundImage: PickedImageData(
          name: 'studio_bg.png',
          bytes: bgBytes,
          extension: 'png',
          sizeBytes: bgBytes.length,
          width: 40,
          height: 20,
        ),
      );
      final bgDecoded = img.decodePng(bgRes.outputBytes)!;
      expect(bgDecoded.width, 32);
      expect(bgDecoded.height, 32);
      expect(bgDecoded.getPixel(0, 0).b, greaterThan(200));
      expect(bgDecoded.getPixel(16, 16).r, greaterThan(180));
    });

    test('cloud engine enforces explicit consent and handles quota/network errors',
        () async {
      final bytes = _createSubjectOnWhitePng();
      final source = PickedImageData(
        name: 'cloud.png',
        bytes: bytes,
        extension: 'png',
        sizeBytes: bytes.length,
        width: 32,
        height: 32,
      );

      await expectLater(
        () => service.removeBackground(
          source: source,
          engine: BgRemovalEngine.cloud,
          cloudApiKey: 'test-key',
          cloudConsentGranted: false,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(cloudClient.callCount, 0);

      cloudClient.errorToThrow = const CloudBgRemovalException(
        'Kuota API habis',
        isQuotaOrAuth: true,
      );
      await expectLater(
        () => service.removeBackground(
          source: source,
          engine: BgRemovalEngine.cloud,
          cloudApiKey: 'test-key',
          cloudConsentGranted: true,
        ),
        throwsA(isA<CloudBgRemovalException>()),
      );
    });

    test('supports cancellation cleanly', () async {
      final bytes = _createSubjectOnWhitePng();
      final token = BgRemovalCancellationToken()..cancel();
      await expectLater(
        () => service.removeBackground(
          source: PickedImageData(
            name: 'cancel.png',
            bytes: bytes,
            extension: 'png',
            sizeBytes: bytes.length,
          ),
          engine: BgRemovalEngine.local,
          cancellationToken: token,
        ),
        throwsA(isA<BgRemovalCancelledException>()),
      );
    });
  });

  group('Phase 4 Widget Flows', () {
    testWidgets('BackgroundRemoverScreen removes bg, switches color/image, and saves on compact 360x640',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final widgetFiles = _FakeBgFileService(
        tempDir: tempDir,
        useMemoryOnly: true,
      );
      final widgetService = BackgroundRemoverService(
        fileService: widgetFiles,
        cloudClient: cloudClient,
        mlKitClient: mlKitClient,
      );

      final subjectBytes = _createSubjectOnWhitePng();
      final bgBytes = _createSolidBluePng();
      widgetFiles.pickQueue.addAll([
        PickedImageData(
          name: 'photo.png',
          bytes: subjectBytes,
          extension: 'png',
          sizeBytes: subjectBytes.length,
          width: 32,
          height: 32,
        ),
        PickedImageData(
          name: 'blue_wall.png',
          bytes: bgBytes,
          extension: 'png',
          sizeBytes: bgBytes.length,
          width: 20,
          height: 20,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: BackgroundRemoverScreen(
            fileService: widgetFiles,
            removerService: widgetService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Pilih Gambar'));
      await tester.tap(find.text('Pilih Gambar'));
      await tester.pumpAndSettle();
      expect(find.text('photo.png'), findsOneWidget);

      await tester.ensureVisible(find.text('Hapus Background'));
      await tester.tap(find.text('Hapus Background'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah Background'), findsOneWidget);

      // Switch to Warna Solid & choose Merah
      await tester.ensureVisible(find.text('Warna Solid'));
      await tester.tap(find.text('Warna Solid'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Merah'));
      await tester.tap(find.text('Merah'));
      await tester.pumpAndSettle();

      // Switch to Gambar Latar & pick background image
      await tester.ensureVisible(find.text('Gambar Latar'));
      await tester.tap(find.text('Gambar Latar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pilih Gambar Background'));
      await tester.tap(find.text('Pilih Gambar Background'));
      await tester.pumpAndSettle();

      // Save result
      await tester.ensureVisible(find.text('Simpan Hasil PNG'));
      await tester.tap(find.text('Simpan Hasil PNG'));
      await tester.pumpAndSettle();
      expect(find.text('Gambar Tersimpan'), findsOneWidget);
    });
  });
}
