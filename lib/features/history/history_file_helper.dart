import 'history_file_helper_stub.dart'
    if (dart.library.io) 'history_file_helper_io.dart';

/// Platform-safe check whether a saved output file still exists on disk.
Future<bool> checkLocalFileExists(String? path) =>
    platformCheckLocalFileExists(path);

Future<String?> openLocalPath(String path) => platformOpenLocalPath(path);

Future<void> shareLocalPath(String path, String fileName, String mimeType) =>
    platformShareLocalPath(path, fileName, mimeType);
