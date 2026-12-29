import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/local_file_models.dart';

@immutable
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.toolKey,
    required this.toolLabel,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.locationLabel,
    required this.createdAtIso,
    this.localPath,
    this.isCloud = false,
  });

  final String id;
  final String toolKey;
  final String toolLabel;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String locationLabel;
  final String createdAtIso;
  final String? localPath;
  final bool isCloud;

  DateTime get createdAt =>
      DateTime.tryParse(createdAtIso) ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'toolKey': toolKey,
        'toolLabel': toolLabel,
        'fileName': fileName,
        'mimeType': mimeType,
        'sizeBytes': sizeBytes,
        'locationLabel': locationLabel,
        'createdAtIso': createdAtIso,
        'localPath': localPath,
        'isCloud': isCloud,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    return HistoryEntry(
      id: (json['id'] as String?) ?? '',
      toolKey: (json['toolKey'] as String?) ?? 'other',
      toolLabel: (json['toolLabel'] as String?) ?? 'Utilitas',
      fileName: (json['fileName'] as String?) ?? 'file',
      mimeType: (json['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      locationLabel: (json['locationLabel'] as String?) ?? '',
      createdAtIso: (json['createdAtIso'] as String?) ??
          DateTime.now().toIso8601String(),
      localPath: json['localPath'] as String?,
      isCloud: (json['isCloud'] as bool?) ?? false,
    );
  }
}

/// Persistent local conversion/tool history stored in [SharedPreferences].
class HistoryService extends ChangeNotifier {
  HistoryService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const String _storageKey = 'privytools_history_entries_v1';
  static const int _maxEntries = 100;

  static final HistoryService instance = HistoryService();

  final DateTime Function() _clock;
  final List<HistoryEntry> _entries = [];
  bool _loaded = false;

  bool get isLoaded => _loaded;
  List<HistoryEntry> get entries => List.unmodifiable(_entries);

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    _entries.clear();
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              _entries.add(HistoryEntry.fromJson(item));
            } else if (item is Map) {
              _entries.add(
                HistoryEntry.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      } catch (_) {
        // Ignore corrupted JSON gracefully.
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> recordFromSavedOutput({
    required String subfolder,
    required SavedOutputFile output,
    bool isCloud = false,
  }) async {
    final mapped = _mapSubfolderToTool(subfolder, output.fileName);
    await record(
      toolKey: mapped.key,
      toolLabel: mapped.label,
      fileName: output.fileName,
      mimeType: output.mimeType,
      sizeBytes: output.sizeBytes,
      locationLabel: output.locationLabel,
      localPath: output.localPath,
      isCloud: isCloud,
    );
  }

  Future<void> record({
    required String toolKey,
    required String toolLabel,
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required String locationLabel,
    String? localPath,
    bool isCloud = false,
  }) async {
    await load();
    final now = _clock();
    final entry = HistoryEntry(
      id: '${now.microsecondsSinceEpoch}_${fileName.hashCode.abs()}',
      toolKey: toolKey,
      toolLabel: toolLabel,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: sizeBytes,
      locationLabel: locationLabel,
      localPath: localPath,
      createdAtIso: now.toIso8601String(),
      isCloud: isCloud,
    );

    _entries.insert(0, entry);
    if (_entries.length > _maxEntries) {
      _entries.removeRange(_maxEntries, _entries.length);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> removeById(String id) async {
    await load();
    _entries.removeWhere((e) => e.id == id);
    await _persist();
    notifyListeners();
  }

  Future<void> clearAll() async {
    await load();
    _entries.clear();
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_entries.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  static ({String key, String label}) _mapSubfolderToTool(
    String subfolder,
    String fileName,
  ) {
    final sf = subfolder.toLowerCase();
    final fn = fileName.toLowerCase();
    if (sf.contains('compress')) {
      return (key: 'compressor', label: 'Kompres Gambar');
    }
    if (sf.contains('background')) {
      return (key: 'background', label: 'Ubah Background');
    }
    if (sf.contains('resiz')) {
      return (key: 'resizer', label: 'Ubah Ukuran Foto');
    }
    if (sf.contains('ocr')) {
      return (key: 'ocr', label: 'Foto ke Teks (OCR)');
    }
    if (sf.contains('scan')) {
      return (key: 'scanner', label: 'Scan Dokumen');
    }
    if (sf.contains('qr')) {
      return (key: 'qr', label: 'QR Tools');
    }
    if (sf.contains('note')) {
      return (key: 'notes', label: 'Note / Catatan');
    }
    if (sf.contains('pdf')) {
      if (fn.contains('doc') || fn.contains('word')) {
        return (key: 'pdf', label: 'Word / Gambar ke PDF');
      }
      return (key: 'pdf', label: 'Konversi PDF');
    }
    return (key: 'other', label: subfolder);
  }
}
