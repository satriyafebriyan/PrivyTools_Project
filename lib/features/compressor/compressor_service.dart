import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';

enum CompressionOutputFormat { auto, jpeg, png, webp }

extension CompressionOutputFormatX on CompressionOutputFormat {
  String get label {
    switch (this) {
      case CompressionOutputFormat.auto:
        return 'Auto';
      case CompressionOutputFormat.jpeg:
        return 'JPG';
      case CompressionOutputFormat.png:
        return 'PNG';
      case CompressionOutputFormat.webp:
        return 'WebP';
    }
  }

  String resolveExtension(String sourceExtension) {
    switch (this) {
      case CompressionOutputFormat.auto:
        final normalized = sourceExtension.toLowerCase();
        if (normalized == 'jpeg') return 'jpg';
        if (kSupportedImageExtensions.contains(normalized)) return normalized;
        return 'jpg';
      case CompressionOutputFormat.jpeg:
        return 'jpg';
      case CompressionOutputFormat.png:
        return 'png';
      case CompressionOutputFormat.webp:
        return 'webp';
    }
  }
}

/// Cooperative cancellation token checked between compression passes.
class CompressionCancellationToken {
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

class CompressionCancelledException implements Exception {
  const CompressionCancelledException();

  @override
  String toString() => 'Compression was cancelled.';
}

class CompressionRequest {
  const CompressionRequest({
    required this.source,
    required this.quality,
    this.targetBytes,
    this.outputFormat = CompressionOutputFormat.auto,
  });

  final PickedImageData source;
  final int quality;
  final int? targetBytes;
  final CompressionOutputFormat outputFormat;
}

class CompressionResult {
  const CompressionResult({
    required this.outputFile,
    required this.outputExtension,
    required this.originalBytes,
    required this.compressedBytes,
    required this.usedQuality,
    required this.targetMet,
    this.targetBytes,
    this.originalWidth,
    this.originalHeight,
    this.outputWidth,
    this.outputHeight,
    this.formatLimitationNote,
  });

  final SavedOutputFile outputFile;
  final String outputExtension;
  final int originalBytes;
  final int compressedBytes;
  final int usedQuality;
  final int? targetBytes;
  final bool targetMet;
  final int? originalWidth;
  final int? originalHeight;
  final int? outputWidth;
  final int? outputHeight;
  final String? formatLimitationNote;

  Uint8List get outputBytes => outputFile.bytes;
  String get outputFileName => outputFile.fileName;

  String get outputResolutionLabel =>
      outputWidth != null && outputHeight != null
          ? '$outputWidth × $outputHeight px'
          : 'Unknown';
}

/// Encodes image bytes with target dimensions, quality, and output format.
abstract class ImageEncoder {
  Future<Uint8List> encode({
    required Uint8List sourceBytes,
    required int quality,
    required int minWidth,
    required int minHeight,
    required String formatExtension,
  });
}

/// Cross-platform encoder backed by `flutter_image_compress` (native Kotlin
/// on Android and HTML5 Canvas via `flutter_image_compress_web` on Web).
class FlutterImageCompressorEncoder implements ImageEncoder {
  const FlutterImageCompressorEncoder();

  @override
  Future<Uint8List> encode({
    required Uint8List sourceBytes,
    required int quality,
    required int minWidth,
    required int minHeight,
    required String formatExtension,
  }) async {
    final format = switch (formatExtension.toLowerCase()) {
      'png' => CompressFormat.png,
      'webp' => CompressFormat.webp,
      _ => CompressFormat.jpeg,
    };

    debugPrint(
      '[PrivyTools][Compress] Invoking FlutterImageCompress.compressWithList: '
      'inputBytes=${sourceBytes.length}, format=$formatExtension, quality=$quality, '
      'minWidth=$minWidth, minHeight=$minHeight',
    );

    final result = await FlutterImageCompress.compressWithList(
      sourceBytes,
      minWidth: minWidth,
      minHeight: minHeight,
      quality: quality.clamp(1, 100),
      format: format,
      autoCorrectionAngle: true,
    );

    debugPrint(
      '[PrivyTools][Compress] Encoder returned outputBytes=${result.length}',
    );
    return result;
  }
}

/// Local image compression service with best-effort target-size optimization.
class ImageCompressorService {
  ImageCompressorService({
    required this._fileService,
    ImageEncoder? encoder,
  }) : _encoder = encoder ?? const FlutterImageCompressorEncoder();

  final LocalFileService _fileService;
  final ImageEncoder _encoder;

  static const int _minSearchQuality = 15;
  static const List<double> _downscaleFactors = [0.75, 0.55, 0.40];

  Future<CompressionResult> compress(
    CompressionRequest request, {
    CompressionCancellationToken? cancellationToken,
    void Function(String status)? onProgress,
  }) async {
    final source = request.source;
    if (source.bytes.isEmpty) {
      throw const FormatException('Source image has no data.');
    }

    final initialQuality = request.quality.clamp(10, 95);
    final outExt = request.outputFormat.resolveExtension(source.extension);
    final baseWidth = source.width ?? 4096;
    final baseHeight = source.height ?? 4096;
    final targetBytes = request.targetBytes;

    void checkCancelled() {
      if (cancellationToken?.isCancelled ?? false) {
        throw const CompressionCancelledException();
      }
    }

    checkCancelled();
    onProgress?.call('Compressing locally at $initialQuality% quality...');

    var bestBytes = await _encoder.encode(
      sourceBytes: source.bytes,
      quality: initialQuality,
      minWidth: baseWidth,
      minHeight: baseHeight,
      formatExtension: outExt,
    );
    var bestQuality = initialQuality;

    if (bestBytes.isEmpty) {
      throw const FormatException('Compression produced an empty image.');
    }

    final isLosslessPng = outExt == 'png';
    if (targetBytes != null && bestBytes.length > targetBytes) {
      // Binary search over quality for lossy formats (JPG / WebP).
      if (!isLosslessPng && initialQuality > _minSearchQuality) {
        int low = _minSearchQuality;
        int high = initialQuality - 1;
        Uint8List? bestUnderTarget;
        int bestUnderTargetQuality = low;
        int pass = 1;

        while (low <= high && pass <= 5) {
          checkCancelled();
          final mid = (low + high) ~/ 2;
          onProgress?.call(
            'Optimizing for target size (pass $pass, $mid% quality)...',
          );
          final candidate = await _encoder.encode(
            sourceBytes: source.bytes,
            quality: mid,
            minWidth: baseWidth,
            minHeight: baseHeight,
            formatExtension: outExt,
          );

          if (candidate.isNotEmpty) {
            if (candidate.length < bestBytes.length) {
              bestBytes = candidate;
              bestQuality = mid;
            }
            if (candidate.length <= targetBytes) {
              bestUnderTarget = candidate;
              bestUnderTargetQuality = mid;
              low = mid + 1;
            } else {
              high = mid - 1;
            }
          } else {
            high = mid - 1;
          }
          pass++;
        }

        if (bestUnderTarget != null) {
          bestBytes = bestUnderTarget;
          bestQuality = bestUnderTargetQuality;
        }
      }

      // If still above target, try controlled resolution downscaling.
      if (bestBytes.length > targetBytes &&
          source.width != null &&
          source.height != null) {
        final scaleQuality = isLosslessPng ? initialQuality : _minSearchQuality;
        for (int i = 0; i < _downscaleFactors.length; i++) {
          checkCancelled();
          final factor = _downscaleFactors[i];
          final scaledW = math.max(320, (source.width! * factor).round());
          final scaledH = math.max(320, (source.height! * factor).round());
          if (scaledW >= source.width! && scaledH >= source.height!) continue;

          onProgress?.call(
            'Adjusting resolution (${scaledW}x$scaledH) to approach target...',
          );
          final candidate = await _encoder.encode(
            sourceBytes: source.bytes,
            quality: scaleQuality,
            minWidth: scaledW,
            minHeight: scaledH,
            formatExtension: outExt,
          );

          if (candidate.isNotEmpty && candidate.length < bestBytes.length) {
            bestBytes = candidate;
            bestQuality = scaleQuality;
          }
          if (bestBytes.length <= targetBytes) break;
        }
      }
    }

    checkCancelled();
    onProgress?.call('Preparing compressed output...');

    final outputFileName = buildOutputFileName(
      originalName: source.name,
      suffix: 'compressed',
      extension: outExt,
    );
    final savedFile = await _fileService.saveOutput(
      subfolder: 'Compressed',
      fileName: outputFileName,
      bytes: bestBytes,
      mimeType: imageMimeTypeForExtension(outExt),
    );

    final outDims = await _fileService.readImageDimensions(bestBytes);
    final targetMet =
        targetBytes == null ? true : bestBytes.length <= targetBytes;

    String? limitationNote;
    if (isLosslessPng &&
        (bestBytes.length >= source.sizeBytes || !targetMet)) {
      limitationNote =
          'PNG uses lossless compression, so quality changes have limited effect on file size. Switch output format to JPG or WebP for stronger size reduction.';
    } else if (!targetMet) {
      limitationNote =
          'Target size (${formatBytes(targetBytes)}) could not be reached with current settings. Try lowering quality, switching to JPG/WebP, or choosing a larger target.';
    }

    return CompressionResult(
      outputFile: savedFile,
      outputExtension: outExt,
      originalBytes: source.sizeBytes,
      compressedBytes: bestBytes.length,
      usedQuality: bestQuality,
      targetBytes: targetBytes,
      targetMet: targetMet,
      originalWidth: source.width,
      originalHeight: source.height,
      outputWidth: outDims?.width,
      outputHeight: outDims?.height,
      formatLimitationNote: limitationNote,
    );
  }
}
