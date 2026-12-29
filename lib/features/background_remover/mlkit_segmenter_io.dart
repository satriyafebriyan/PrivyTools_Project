import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:image/image.dart' as img;

import 'mlkit_segmenter.dart';

MlKitSegmenterClient createPlatformMlKitSegmenter() =>
    const IoMlKitSegmenterClient();

/// Android implementation using `google_mlkit_selfie_segmentation`.
class IoMlKitSegmenterClient implements MlKitSegmenterClient {
  const IoMlKitSegmenterClient();

  @override
  Future<Uint8List> segmentPerson(Uint8List imageBytes) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw const MlKitUnavailableException(
        'Google ML Kit Selfie Segmentation hanya berjalan di perangkat Android/iOS. Gunakan Mode Lokal Warna atau Cloud AI.',
      );
    }

    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw const FormatException('Gambar tidak valid atau rusak.');
    }

    final rgba = img.bakeOrientation(decoded).convert(numChannels: 4);
    final tempDir = await Directory.systemTemp.createTemp('privytools_mlkit_');
    final tempFile = File('${tempDir.path}${Platform.pathSeparator}input.png');
    final segmenter = SelfieSegmenter(
      mode: SegmenterMode.single,
      enableRawSizeMask: false,
    );

    try {
      await tempFile.writeAsBytes(img.encodePng(rgba), flush: true);
      final inputImage = InputImage.fromFilePath(tempFile.path);
      final mask = await segmenter.processImage(inputImage);

      if (mask == null ||
          mask.width <= 0 ||
          mask.height <= 0 ||
          mask.confidences.length < mask.width * mask.height) {
        throw const MlKitUnavailableException(
          'ML Kit tidak dapat mendeteksi subjek manusia pada gambar ini.',
        );
      }

      final out = img.Image.from(rgba);
      final maskW = mask.width;
      final maskH = mask.height;
      final imgW = out.width;
      final imgH = out.height;
      final confidences = mask.confidences;

      // Bilinear interpolation over the ML Kit confidence mask avoids jagged
      // staircase edges when upscaling 256x256 masks onto high-res photos.
      final scaleX = maskW > 1 && imgW > 1 ? (maskW - 1) / (imgW - 1) : 0.0;
      final scaleY = maskH > 1 && imgH > 1 ? (maskH - 1) / (imgH - 1) : 0.0;

      for (int y = 0; y < imgH; y++) {
        final fy = y * scaleY;
        final y0 = fy.floor().clamp(0, maskH - 1);
        final y1 = (y0 + 1).clamp(0, maskH - 1);
        final dy = fy - y0;
        final row0 = y0 * maskW;
        final row1 = y1 * maskW;

        for (int x = 0; x < imgW; x++) {
          final fx = x * scaleX;
          final x0 = fx.floor().clamp(0, maskW - 1);
          final x1 = (x0 + 1).clamp(0, maskW - 1);
          final dx = fx - x0;

          final c00 = confidences[row0 + x0];
          final c10 = confidences[row0 + x1];
          final c01 = confidences[row1 + x0];
          final c11 = confidences[row1 + x1];

          final top = c00 + (c10 - c00) * dx;
          final bottom = c01 + (c11 - c01) * dx;
          final conf = (top + (bottom - top) * dy).clamp(0.0, 1.0);

          final px = out.getPixel(x, y);
          // Clean low-confidence background noise and smooth transition edge.
          if (conf < 0.22) {
            px.a = 0;
          } else if (conf > 0.85) {
            px.a = 255;
          } else {
            final normalized = ((conf - 0.22) / 0.63).clamp(0.0, 1.0);
            px.a = (normalized * 255).round();
          }
        }
      }

      return Uint8List.fromList(img.encodePng(out));
    } finally {
      await segmenter.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }
}
