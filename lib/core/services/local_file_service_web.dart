import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

import '../../features/history/history_service.dart';
import 'local_file_service.dart';

LocalFileService createPlatformLocalFileService() =>
    const WebLocalFileService();

/// Flutter Web implementation of [LocalFileService].
class WebLocalFileService extends BaseLocalFileService {
  const WebLocalFileService();

  @override
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final output = SavedOutputFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      locationLabel: 'Ready in browser memory (use Open or Download)',
      localPath: null,
    );

    try {
      await HistoryService.instance.recordFromSavedOutput(
        subfolder: subfolder,
        output: output,
      );
    } catch (_) {
      // Best-effort history logging.
    }

    return output;
  }

  @override
  Future<bool> exportCopy(SavedOutputFile output) async {
    await FilePicker.saveFile(
      dialogTitle: 'Download file',
      fileName: output.fileName,
      bytes: output.bytes,
      mimeType: output.mimeType,
    );
    return true;
  }

  @override
  Future<FileOpenOutcome> openOutput(SavedOutputFile output) async {
    try {
      final blob = web.Blob(
        [output.bytes.toJS].toJS,
        web.BlobPropertyBag(type: output.mimeType),
      );
      final url = web.URL.createObjectURL(blob);
      final opened = web.window.open(url, '_blank');

      // Delay revocation so the new browser tab finishes reading the Blob URL.
      Future<void>.delayed(const Duration(seconds: 60), () {
        web.URL.revokeObjectURL(url);
      });

      if (opened == null) {
        return const FileOpenOutcome(
          FileOpenStatus.error,
          'Pop-up was blocked by the browser. Use Download instead.',
        );
      }
      return const FileOpenOutcome(FileOpenStatus.success);
    } catch (error) {
      return FileOpenOutcome(FileOpenStatus.error, error.toString());
    }
  }

  @override
  Future<void> shareOutput(SavedOutputFile output) async {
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
        downloadFallbackEnabled: true,
      ),
    );
  }

  @override
  Future<void> clearTemporaryFiles() async {
    // Browsers manage memory-backed file inputs automatically.
  }
}
