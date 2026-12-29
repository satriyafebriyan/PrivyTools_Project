import 'dart:typed_data';

import 'mlkit_segmenter.dart';

MlKitSegmenterClient createPlatformMlKitSegmenter() =>
    const WebMlKitSegmenterClient();

class WebMlKitSegmenterClient implements MlKitSegmenterClient {
  const WebMlKitSegmenterClient();

  @override
  Future<Uint8List> segmentPerson(Uint8List imageBytes) async {
    throw const MlKitUnavailableException(
      'Google ML Kit Selfie Segmentation hanya berjalan secara native di Android. Gunakan Mode Lokal Warna atau Cloud AI di Web.',
    );
  }
}
