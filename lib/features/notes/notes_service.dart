import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/local_file_service.dart';
import '../../core/utils/file_formatters.dart';

enum NoteCategory { umum, kuliah, keluarga, penting }

extension NoteCategoryX on NoteCategory {
  String get label {
    switch (this) {
      case NoteCategory.umum:
        return 'Umum';
      case NoteCategory.kuliah:
        return 'Kuliah';
      case NoteCategory.keluarga:
        return 'Keluarga';
      case NoteCategory.penting:
        return 'Penting';
    }
  }

  static NoteCategory fromName(String? raw) {
    return NoteCategory.values.firstWhere(
      (c) => c.name == raw,
      orElse: () => NoteCategory.umum,
    );
  }
}

@immutable
class NoteChecklistItem {
  const NoteChecklistItem({
    required this.text,
    this.done = false,
  });

  final String text;
  final bool done;

  NoteChecklistItem copyWith({String? text, bool? done}) => NoteChecklistItem(
        text: text ?? this.text,
        done: done ?? this.done,
      );

  Map<String, dynamic> toJson() => {'text': text, 'done': done};

  factory NoteChecklistItem.fromJson(Map<String, dynamic> json) =>
      NoteChecklistItem(
        text: (json['text'] as String?) ?? '',
        done: (json['done'] as bool?) ?? false,
      );
}

@immutable
class NoteItem {
  const NoteItem({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.updatedAtIso,
    this.isPinned = false,
    this.isLocked = false,
    this.checklist = const [],
  });

  final String id;
  final String title;
  final String content;
  final NoteCategory category;
  final String updatedAtIso;
  final bool isPinned;
  final bool isLocked;
  final List<NoteChecklistItem> checklist;

  DateTime get updatedAt => DateTime.tryParse(updatedAtIso) ?? DateTime.now();

  NoteItem copyWith({
    String? title,
    String? content,
    NoteCategory? category,
    String? updatedAtIso,
    bool? isPinned,
    bool? isLocked,
    List<NoteChecklistItem>? checklist,
  }) {
    return NoteItem(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      isPinned: isPinned ?? this.isPinned,
      isLocked: isLocked ?? this.isLocked,
      checklist: checklist ?? this.checklist,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'category': category.name,
        'updatedAtIso': updatedAtIso,
        'isPinned': isPinned,
        'isLocked': isLocked,
        'checklist': checklist.map((c) => c.toJson()).toList(),
      };

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    final rawChecklist = json['checklist'];
    final items = <NoteChecklistItem>[];
    if (rawChecklist is List) {
      for (final entry in rawChecklist) {
        if (entry is Map) {
          items.add(
            NoteChecklistItem.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    return NoteItem(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      category: NoteCategoryX.fromName(json['category'] as String?),
      updatedAtIso: (json['updatedAtIso'] as String?) ??
          DateTime.now().toIso8601String(),
      isPinned: (json['isPinned'] as bool?) ?? false,
      isLocked: (json['isLocked'] as bool?) ?? false,
      checklist: items,
    );
  }
}

/// Persistent offline notes service with PIN-locked private notes,
/// checklists, categories, OCR import, and PDF export.
class NotesService extends ChangeNotifier {
  NotesService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const String _notesStorageKey = 'privytools_notes_v1';
  static const String _pinHashStorageKey = 'privytools_notes_pin_hash_v1';

  static final NotesService instance = NotesService();

  final DateTime Function() _clock;
  final List<NoteItem> _notes = [];
  String _pinHash = '';
  bool _loaded = false;

  bool get isLoaded => _loaded;
  bool get hasPin => _pinHash.isNotEmpty;

  List<NoteItem> get notes {
    final sorted = List<NoteItem>.from(_notes)
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return List.unmodifiable(sorted);
  }

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    final prefs = await SharedPreferences.getInstance();
    _pinHash = (prefs.getString(_pinHashStorageKey) ?? '').trim();
    _notes.clear();
    final raw = prefs.getString(_notesStorageKey);
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              _notes.add(NoteItem.fromJson(Map<String, dynamic>.from(item)));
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

  Future<void> setPin(String pin) async {
    await load();
    final cleaned = pin.trim();
    if (cleaned.length < 4 || cleaned.length > 6 || int.tryParse(cleaned) == null) {
      throw const FormatException('PIN harus terdiri dari 4–6 angka.');
    }
    _pinHash = _hashPin(cleaned);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashStorageKey, _pinHash);
    notifyListeners();
  }

  bool verifyPin(String candidate) {
    if (_pinHash.isEmpty) return true;
    return _hashPin(candidate.trim()) == _pinHash;
  }

  Future<NoteItem> upsertNote({
    String? id,
    required String title,
    required String content,
    NoteCategory category = NoteCategory.umum,
    bool isPinned = false,
    bool isLocked = false,
    List<NoteChecklistItem> checklist = const [],
  }) async {
    await load();
    final now = _clock();
    final effectiveTitle = title.trim().isEmpty ? 'Catatan Tanpa Judul' : title.trim();
    final noteId = (id != null && id.isNotEmpty)
        ? id
        : 'note_${now.microsecondsSinceEpoch}';

    final updated = NoteItem(
      id: noteId,
      title: effectiveTitle,
      content: content.trim(),
      category: category,
      updatedAtIso: now.toIso8601String(),
      isPinned: isPinned,
      isLocked: isLocked && hasPin,
      checklist: checklist,
    );

    final idx = _notes.indexWhere((n) => n.id == noteId);
    if (idx >= 0) {
      _notes[idx] = updated;
    } else {
      _notes.insert(0, updated);
    }

    await _persist();
    notifyListeners();
    return updated;
  }

  Future<void> togglePin(String id) async {
    await load();
    final idx = _notes.indexWhere((n) => n.id == id);
    if (idx < 0) return;
    _notes[idx] = _notes[idx].copyWith(isPinned: !_notes[idx].isPinned);
    await _persist();
    notifyListeners();
  }

  Future<void> toggleChecklistItem(String noteId, int itemIndex) async {
    await load();
    final idx = _notes.indexWhere((n) => n.id == noteId);
    if (idx < 0) return;
    final note = _notes[idx];
    if (itemIndex < 0 || itemIndex >= note.checklist.length) return;
    final nextList = List<NoteChecklistItem>.from(note.checklist);
    nextList[itemIndex] = nextList[itemIndex].copyWith(
      done: !nextList[itemIndex].done,
    );
    _notes[idx] = note.copyWith(
      checklist: nextList,
      updatedAtIso: _clock().toIso8601String(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> deleteNote(String id) async {
    await load();
    _notes.removeWhere((n) => n.id == id);
    await _persist();
    notifyListeners();
  }

  /// Exports any note (title, category, body, and checklist) to a clean A4 PDF.
  Future<SavedOutputFile> exportNoteToPdf({
    required NoteItem note,
    required LocalFileService fileService,
  }) async {
    final doc = pw.Document(
      creator: 'PrivyTools',
      producer: 'PrivyTools Notes PDF Engine',
      title: note.title,
    );

    final widgets = <pw.Widget>[
      pw.Text(
        _safePdfAscii(note.title),
        style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        'Kategori: ${note.category.label} | PrivyTools Notes',
        style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
      ),
      pw.Divider(color: PdfColors.grey400),
      pw.SizedBox(height: 8),
    ];

    if (note.content.isNotEmpty) {
      for (final para in note.content.split('\n')) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Text(
              _safePdfAscii(para),
              style: const pw.TextStyle(fontSize: 11.5, lineSpacing: 2),
            ),
          ),
        );
      }
    }

    if (note.checklist.isNotEmpty) {
      widgets.add(pw.SizedBox(height: 10));
      widgets.add(
        pw.Text(
          'Checklist:',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
      );
      widgets.add(pw.SizedBox(height: 6));
      for (final item in note.checklist) {
        final mark = item.done ? '[v]' : '[ ]';
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(
              '$mark ${_safePdfAscii(item.text)}',
              style: pw.TextStyle(
                fontSize: 11,
                decoration: item.done
                    ? pw.TextDecoration.lineThrough
                    : pw.TextDecoration.none,
              ),
            ),
          ),
        );
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(42),
        build: (_) => widgets,
      ),
    );

    final bytes = await doc.save();
    final fileName = buildOutputFileName(
      originalName: sanitizeFileNameStem(note.title, fallback: 'catatan'),
      suffix: 'note',
      extension: 'pdf',
    );
    return fileService.saveOutput(
      subfolder: 'NotesPDF',
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/pdf',
    );
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _notesStorageKey,
      jsonEncode(_notes.map((n) => n.toJson()).toList()),
    );
  }

  /// Deterministic multi-round salted digest for local PIN verification
  /// (never stores plaintext PIN in SharedPreferences).
  static String _hashPin(String pin) {
    final bytes = utf8.encode('privytools_salt_v1::$pin::satriya');
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (int round = 0; round < 64; round++) {
      for (final b in bytes) {
        h1 ^= (b + round) & 0xff;
        h1 = (h1 * 0x01000193) & 0xffffffff;
        h2 ^= (h1 ^ b) & 0xff;
        h2 = ((h2 << 5) | (h2 >>> 27)) & 0xffffffff;
        h2 = (h2 * 0x85ebca6b) & 0xffffffff;
      }
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  static String _safePdfAscii(String input) {
    final sb = StringBuffer();
    for (final rune in input.runes) {
      if ((rune >= 0x20 && rune <= 0x7E) || (rune >= 0xA1 && rune <= 0xFF)) {
        sb.writeCharCode(rune);
      } else if (rune == 0x2013 || rune == 0x2014) {
        sb.write('-');
      } else if (rune == 0x2018 || rune == 0x2019) {
        sb.write("'");
      } else if (rune == 0x201C || rune == 0x201D) {
        sb.write('"');
      } else if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        sb.write(' ');
      }
    }
    return sb.toString();
  }
}
