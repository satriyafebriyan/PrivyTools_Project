import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

Future<bool> platformCheckLocalFileExists(String? path) async {
  if (path == null || path.trim().isEmpty) return false;
  try {
    return await File(path).exists();
  } catch (_) {
    return false;
  }
}

Future<String?> platformOpenLocalPath(String path) async {
  try {
    final res = await OpenFilex.open(path);
    if (res.type == ResultType.done) return null;
    return res.message.isNotEmpty
        ? res.message
        : 'Tidak ada aplikasi untuk membuka file ini.';
  } catch (e) {
    return e.toString();
  }
}

Future<void> platformShareLocalPath(
  String path,
  String fileName,
  String mimeType,
) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(path, name: fileName, mimeType: mimeType)],
      subject: fileName,
    ),
  );
}
