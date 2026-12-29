import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';

enum ResizeOutputFormat { jpg, png, webp }

extension ResizeOutputFormatX on ResizeOutputFormat {
  String get label {
    switch (this) {
      case ResizeOutputFormat.jpg:
        return 'JPG';
      case ResizeOutputFormat.png:
        return 'PNG';
      case ResizeOutputFormat.webp:
        return 'WebP';
    }
  }

  String get extension {
    switch (this) {
      case ResizeOutputFormat.jpg:
        return 'jpg';
      case ResizeOutputFormat.png:
        return 'png';
      case ResizeOutputFormat.webp:
        return 'webp';
    }
  }
}

enum ResizeFitMode { coverCrop, contain, stretch }

extension ResizeFitModeX on ResizeFitMode {
  String get label {
    switch (this) {
      case ResizeFitMode.coverCrop:
        return 'Crop Rapi';
      case ResizeFitMode.contain:
        return 'Jaga Rasio';
      case ResizeFitMode.stretch:
        return 'Tepat W×H';
    }
  }
}

class ImageResizePreset {
  const ImageResizePreset({
    required this.label,
    required this.width,
    required this.height,
    required this.subtitle,
  });

  final String label;
  final int width;
  final int height;
  final String subtitle;
}

const List<ImageResizePreset> kImageResizePresets = [
  ImageResizePreset(
    label: 'Pas Foto 2×3',
    width: 236,
    height: 354,
    subtitle: '300 DPI',
  ),
  ImageResizePreset(
    label: 'Pas Foto 3×4',
    width: 354,
    height: 472,
    subtitle: '300 DPI',
  ),
  ImageResizePreset(
    label: 'Pas Foto 4×6',
    width: 472,
    height: 709,
    subtitle: '300 DPI',
  ),
  ImageResizePreset(
    label: '1:1 Persegi',
    width: 1080,
    height: 1080,
    subtitle: '1080×1080',
  ),
  ImageResizePreset(
    label: '4:5 Potret',
    width: 1080,
    height: 1350,
    subtitle: '1080×1350',
  ),
  ImageResizePreset(
    label: '16:9 HD',
    width: 1280,
    height: 720,
    subtitle: '1280×720',
  ),
  ImageResizePreset(
    label: 'Full HD',
    width: 1920,
    height: 1080,
    subtitle: '1920×1080',
  ),
];

class ImageResizeResult {
  const ImageResizeResult({
    required this.outputFile,
    required this.originalWidth,
    required this.originalHeight,
    required this.outputWidth,
    required this.outputHeight,
    required this.originalBytes,
    required this.outputExtension,
    this.formatNote,
  });

  final SavedOutputFile outputFile;
  final int originalWidth;
  final int originalHeight;
  final int outputWidth;
  final int outputHeight;
  final int originalBytes;
  final String outputExtension;
  final String? formatNote;

  Uint8List get outputBytes => outputFile.bytes;
  String get fileName => outputFile.fileName;
  int get sizeBytes => outputFile.sizeBytes;
}

/// 100% offline local image resizer supporting exact pixel dimensions,
/// Indonesian Pas Foto presets (2x3, 3x4, 4x6), ratio-preserving crop/fit,
/// and JPG/PNG/WebP conversion.
class ImageResizerService {
  ImageResizerService({required this._fileService});

  final LocalFileService _fileService;

  Future<ImageResizeResult> resize({
    required PickedImageData source,
    required int targetWidth,
    required int targetHeight,
    ResizeFitMode fitMode = ResizeFitMode.coverCrop,
    ResizeOutputFormat outputFormat = ResizeOutputFormat.jpg,
    int quality = 90,
  }) async {
    if (source.bytes.isEmpty) {
      throw const FormatException('File gambar kosong atau tidak terbaca.');
    }
    if (targetWidth < 16 ||
        targetHeight < 16 ||
        targetWidth > 8000 ||
        targetHeight > 8000) {
      throw const FormatException(
        'Lebar dan tinggi harus berada di antara 16 px hingga 8000 px.',
      );
    }

    final decoded = img.decodeImage(source.bytes);
    if (decoded == null) {
      throw const FormatException(
        'Format gambar tidak didukung atau file rusak.',
      );
    }
    final oriented = img.bakeOrientation(decoded);
    final origW = oriented.width;
    final origH = oriented.height;

    final img.Image resized;
    switch (fitMode) {
      case ResizeFitMode.stretch:
        resized = img.copyResize(
          oriented,
          width: targetWidth,
          height: targetHeight,
          interpolation: img.Interpolation.cubic,
        );
      case ResizeFitMode.contain:
        final scale = math.min(targetWidth / origW, targetHeight / origH);
        final outW = math.max(1, (origW * scale).round());
        final outH = math.max(1, (origH * scale).round());
        resized = img.copyResize(
          oriented,
          width: outW,
          height: outH,
          interpolation: img.Interpolation.cubic,
        );
      case ResizeFitMode.coverCrop:
        final srcRatio = origW / origH;
        final dstRatio = targetWidth / targetHeight;
        final int scaledW;
        final int scaledH;
        if (srcRatio > dstRatio) {
          scaledH = targetHeight;
          scaledW = math.max(targetWidth, (targetHeight * srcRatio).round());
        } else {
          scaledW = targetWidth;
          scaledH = math.max(targetHeight, (targetWidth / srcRatio).round());
        }
        final scaled = img.copyResize(
          oriented,
          width: scaledW,
          height: scaledH,
          interpolation: img.Interpolation.cubic,
        );
        final cropX = ((scaled.width - targetWidth) / 2)
            .round()
            .clamp(0, math.max(0, scaled.width - targetWidth))
            .toInt();
        final cropY = ((scaled.height - targetHeight) / 2)
            .round()
            .clamp(0, math.max(0, scaled.height - targetHeight))
            .toInt();
        resized = img.copyCrop(
          scaled,
          x: cropX,
          y: cropY,
          width: targetWidth,
          height: targetHeight,
        );
    }

    final clampedQuality = quality.clamp(10, 100);
    String actualExt = outputFormat.extension;
    String? formatNote;
    Uint8List outBytes;

    if (outputFormat == ResizeOutputFormat.png) {
      outBytes = Uint8List.fromList(img.encodePng(resized));
    } else if (outputFormat == ResizeOutputFormat.webp) {
      final pngSeed = Uint8List.fromList(img.encodePng(resized));
      final webpBytes = await _tryEncodeWebp(
        pngSeed,
        width: resized.width,
        height: resized.height,
        quality: clampedQuality,
      );
      if (webpBytes != null && webpBytes.isNotEmpty) {
        outBytes = webpBytes;
      } else {
        actualExt = 'jpg';
        outBytes = Uint8List.fromList(
          img.encodeJpg(resized, quality: clampedQuality),
        );
        formatNote =
            'Encoder WebP tidak tersedia pada platform ini; hasil disimpan sebagai JPG berkualitas tinggi.';
      }
    } else {
      outBytes = Uint8List.fromList(
        img.encodeJpg(resized, quality: clampedQuality),
      );
    }

    final fileName = buildOutputFileName(
      originalName: source.name,
      suffix: '${resized.width}x${resized.height}',
      extension: actualExt,
    );
    final saved = await _fileService.saveOutput(
      subfolder: 'Resized',
      fileName: fileName,
      bytes: outBytes,
      mimeType: imageMimeTypeForExtension(actualExt),
    );

    return ImageResizeResult(
      outputFile: saved,
      originalWidth: origW,
      originalHeight: origH,
      outputWidth: resized.width,
      outputHeight: resized.height,
      originalBytes: source.sizeBytes,
      outputExtension: actualExt,
      formatNote: formatNote,
    );
  }

  Future<Uint8List?> _tryEncodeWebp(
    Uint8List pngBytes, {
    required int width,
    required int height,
    required int quality,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await FlutterImageCompress.compressWithList(
        pngBytes,
        minWidth: width,
        minHeight: height,
        quality: quality,
        format: CompressFormat.webp,
      );
    } catch (_) {
      return null;
    }
  }
}
