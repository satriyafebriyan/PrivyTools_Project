import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/history/history_service.dart';
import 'local_file_service.dart';

LocalFileService createPlatformLocalFileService() =>
    const IoLocalFileService();

/// Android and native IO implementation of [LocalFileService].
class IoLocalFileService extends BaseLocalFileService {
  const IoLocalFileService();

  @override
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final baseDir = await _resolveBaseOutputDirectory();
    final outputDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}PrivyTools${Platform.pathSeparator}$subfolder',
    );
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }
    final target = File(
      '${outputDir.path}${Platform.pathSeparator}$fileName',
    );
    final saved = await target.writeAsBytes(bytes, flush: true);

    final output = SavedOutputFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      locationLabel: saved.path,
      localPath: saved.path,
    );

    try {
      await HistoryService.instance.recordFromSavedOutput(
        subfolder: subfolder,
        output: output,
      );
    } catch (_) {
      // Best-effort history logging; never fail file save.
    }

    return output;
  }

  Future<Directory> _resolveBaseOutputDirectory() async {
    if (Platform.isAndroid) {
      final external = await getExternalStorageDirectory();
      if (external != null) return external;
    }
    return getApplicationDocumentsDirectory();
  }

  @override
  Future<bool> exportCopy(SavedOutputFile output) async {
    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Save copy to device',
      fileName: output.fileName,
      bytes: output.bytes,
      mimeType: output.mimeType,
    );
    return savedUri != null;
  }

  @override
  Future<FileOpenOutcome> openOutput(SavedOutputFile output) async {
    final path = output.localPath;
    if (path == null || path.isEmpty) {
      return const FileOpenOutcome(
        FileOpenStatus.error,
        'No local file path is available to open.',
      );
    }

    try {
      final result = await OpenFilex.open(path);
      switch (result.type) {
        case ResultType.done:
          return const FileOpenOutcome(FileOpenStatus.success);
        case ResultType.noAppToOpen:
          return FileOpenOutcome(FileOpenStatus.noAppFound, result.message);
        case ResultType.permissionDenied:
          return FileOpenOutcome(
            FileOpenStatus.permissionDenied,
            result.message,
          );
        case ResultType.fileNotFound:
        case ResultType.error:
          return FileOpenOutcome(FileOpenStatus.error, result.message);
      }
    } catch (error) {
      return FileOpenOutcome(FileOpenStatus.error, error.toString());
    }
  }

  @override
  Future<void> shareOutput(SavedOutputFile output) async {
    final path = output.localPath;
    if (path != null && path.isNotEmpty) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: output.mimeType, name: output.fileName)],
          subject: output.fileName,
        ),
      );
      return;
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            output.bytes,
            mimeType: output.mimeType,
            name: output.fileName,
          ),
        ],
        subject: output.fileName,
      ),
    );
  }

  @override
  Future<void> clearTemporaryFiles() async {
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (_) {
      // Safe best-effort cleanup of picker cache; ignore platform no-ops.
    }
  }
}
