import 'mlkit_segmenter.dart';

MlKitSegmenterClient createPlatformMlKitSegmenter() {
  throw const MlKitUnavailableException(
    'ML Kit Selfie Segmentation tidak tersedia pada platform ini.',
  );
}
