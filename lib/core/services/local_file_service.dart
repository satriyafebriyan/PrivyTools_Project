import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../utils/file_formatters.dart';
import 'local_file_models.dart';
import 'local_file_service_stub.dart'
    if (dart.library.io) 'local_file_service_io.dart'
    if (dart.library.js_interop) 'local_file_service_web.dart';

export 'local_file_models.dart';

/// Platform-independent abstraction for picking, inspecting, saving, opening,
/// and sharing local files across Android and Flutter Web.
abstract class LocalFileService {
  factory LocalFileService.platform() => createPlatformLocalFileService();

  Future<PickedImageData?> pickSingleImage();
  Future<ImagePickBatchResult> pickMultipleImages();
  Future<PickedDocxData?> pickSingleDocx();
  Future<({int width, int height})?> readImageDimensions(Uint8List bytes);
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  });
  Future<bool> exportCopy(SavedOutputFile output);
  Future<FileOpenOutcome> openOutput(SavedOutputFile output);
  Future<void> shareOutput(SavedOutputFile output);
  Future<void> clearTemporaryFiles();
}

/// Shared picker, validation, and dimension-reading logic used by both
/// Android/IO and Web implementations.
abstract class BaseLocalFileService implements LocalFileService {
  const BaseLocalFileService();

  @override
  Future<PickedImageData?> pickSingleImage() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select an image',
      type: FileType.custom,
      allowedExtensions: kSupportedImageExtensions,
    );
    if (file == null) {
      debugPrint('[PrivyTools][Picker] Single image pick cancelled.');
      return null;
    }
    return _loadPickedImage(file);
  }

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Select images',
      type: FileType.custom,
      allowedExtensions: kSupportedImageExtensions,
    );
    if (files.isEmpty) {
      debugPrint('[PrivyTools][Picker] Multi image pick cancelled.');
      return const ImagePickBatchResult(
        picked: [],
        skippedNames: [],
        wasCancelled: true,
      );
    }

    final picked = <PickedImageData>[];
    final skipped = <String>[];
    for (final file in files) {
      try {
        picked.add(await _loadPickedImage(file));
      } catch (error, stackTrace) {
        debugPrint(
          '[PrivyTools][Picker] Skipped "${file.name}": $error\n$stackTrace',
        );
        skipped.add(file.name);
      }
    }

    return ImagePickBatchResult(
      picked: picked,
      skippedNames: skipped,
      wasCancelled: false,
    );
  }

  @override
  Future<PickedDocxData?> pickSingleDocx() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select a DOCX document',
      type: FileType.custom,
      allowedExtensions: kSupportedDocxExtensions,
    );
    if (file == null) {
      debugPrint('[PrivyTools][Picker] DOCX pick cancelled.');
      return null;
    }

    final ext = extensionOf(file.name);
    if (ext == 'doc') {
      throw const FormatException(
        'Legacy .doc format is not supported. Please save or export the document as .docx first.',
      );
    }
    if (!kSupportedDocxExtensions.contains(ext)) {
      throw FormatException(
        'Unsupported document format "${ext.isEmpty ? 'unknown' : ext.toUpperCase()}". Please choose a .docx file.',
      );
    }

    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (error, stackTrace) {
      debugPrint(
        '[PrivyTools][Picker] Failed to read DOCX bytes for "${file.name}": $error\n$stackTrace',
      );
      throw const FormatException(
        'Unable to read bytes from the selected document.',
      );
    }

    if (bytes.isEmpty) {
      throw const FormatException(
        'The selected document is empty or cannot be read.',
      );
    }

    // Detect legacy OLE2 Compound File header (e.g. .doc renamed to .docx or encrypted Office container).
    if (bytes.length >= 8 &&
        bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0) {
      throw const FormatException(
        'This file uses the legacy binary Office container (or is encrypted), which is not supported. Please use a standard unencrypted .docx file.',
      );
    }

    // DOCX files are ZIP archives starting with PK\x03\x04 (or PK\x05\x06 for empty ZIP).
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw const FormatException(
        'The selected file is corrupted or not a valid DOCX archive.',
      );
    }

    return PickedDocxData(
      name: file.name,
      bytes: bytes,
      sizeBytes: bytes.length,
    );
  }

  Future<PickedImageData> _loadPickedImage(PlatformFile file) async {
    final ext = extensionOf(file.name);
    final mimeType = imageMimeTypeForExtension(ext);
    final reportedSize = await file.length();
    debugPrint(
      '[PrivyTools][Picker] File="${file.name}", ext="$ext", mime="$mimeType", reportedSize=$reportedSize',
    );

    if (!kSupportedImageExtensions.contains(ext)) {
      throw FormatException(
        'Unsupported image format "${ext.isEmpty ? 'unknown' : ext.toUpperCase()}". Please choose JPG, PNG, or WebP.',
      );
    }

    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (error, stackTrace) {
      debugPrint(
        '[PrivyTools][Picker] Failed to read bytes for "${file.name}": $error\n$stackTrace',
      );
      throw const FormatException(
        'Unable to read bytes from the selected file.',
      );
    }

    debugPrint(
      '[PrivyTools][Picker] Read bytes=${bytes.length} for "${file.name}"',
    );
    if (bytes.isEmpty) {
      throw const FormatException(
        'The selected file is empty or cannot be read.',
      );
    }

    final dimensions = await readImageDimensions(bytes);
    debugPrint(
      '[PrivyTools][Picker] Decoded dimensions=$dimensions for "${file.name}"',
    );
    if (dimensions == null) {
      throw const FormatException(
        'The selected file is corrupted or not a valid image.',
      );
    }

    return PickedImageData(
      name: file.name,
      bytes: bytes,
      extension: ext,
      sizeBytes: bytes.length,
      width: dimensions.width,
      height: dimensions.height,
    );
  }

  @override
  Future<({int width, int height})?> readImageDimensions(
    Uint8List bytes,
  ) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final width = descriptor.width;
      final height = descriptor.height;
      if (width <= 0 || height <= 0) return null;
      return (width: width, height: height);
    } on UnsupportedError catch (error) {
      // Flutter Web's ImageDescriptor.encoded does not populate width/height;
      // fall back to instantiateImageCodec to validate & read image size.
      debugPrint(
        '[PrivyTools][ImageDecode] ImageDescriptor fallback to codec: $error',
      );
      return _readImageDimensionsViaCodec(bytes);
    } catch (error, stackTrace) {
      debugPrint(
        '[PrivyTools][ImageDecode] ImageDescriptor failed: $error\n$stackTrace',
      );
      return null;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  Future<({int width, int height})?> _readImageDimensionsViaCodec(
    Uint8List bytes,
  ) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final width = image.width;
      final height = image.height;
      if (width <= 0 || height <= 0) return null;
      return (width: width, height: height);
    } catch (error, stackTrace) {
      debugPrint(
        '[PrivyTools][ImageDecode] instantiateImageCodec failed: $error\n$stackTrace',
      );
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }
}
