Future<bool> platformCheckLocalFileExists(String? path) async => false;

Future<String?> platformOpenLocalPath(String path) async =>
    'Membuka file dari riwayat hanya tersedia di perangkat Android.';

Future<void> platformShareLocalPath(
  String path,
  String fileName,
  String mimeType,
) async {}
