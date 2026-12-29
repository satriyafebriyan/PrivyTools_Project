import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/local_file_service.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../models/tool_item.dart';
import 'notes_service.dart';

/// Offline Note / Catatan screen with categories, pinned notes, interactive
/// checklists, PIN-locked private notes, and 1-tap PDF export.
class NotesScreen extends StatefulWidget {
  const NotesScreen({
    super.key,
    this.notesService,
    this.fileService,
  });

  final NotesService? notesService;
  final LocalFileService? fileService;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  late final NotesService _notesService;
  late final LocalFileService _fileService;
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  NoteCategory? _categoryFilter;
  bool _onlyLocked = false;

  @override
  void initState() {
    super.initState();
    _notesService = widget.notesService ?? NotesService.instance;
    _fileService = widget.fileService ?? LocalFileService.platform();
    _notesService.load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<bool> _ensurePinConfigured() async {
    if (_notesService.hasPin) return true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SetPinDialog(notesService: _notesService),
    );
    return saved ?? false;
  }

  Future<bool> _promptUnlockPin() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _UnlockPinDialog(notesService: _notesService),
    );
    return ok ?? false;
  }

  Future<void> _openEditor({NoteItem? existing}) async {
    if (existing != null && existing.isLocked) {
      final unlocked = await _promptUnlockPin();
      if (!unlocked || !mounted) return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NoteEditorPage(
          notesService: _notesService,
          fileService: _fileService,
          existing: existing,
          onEnsurePin: _ensurePinConfigured,
        ),
      ),
    );
  }

  Color _categoryColor(NoteCategory cat) {
    return switch (cat) {
      NoteCategory.kuliah => const Color(0xFF2563EB),
      NoteCategory.keluarga => const Color(0xFF0D9488),
      NoteCategory.penting => const Color(0xFFDC2626),
      NoteCategory.umum => const Color(0xFF64748B),
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Note / Catatan'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catatan Baru'),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _notesService,
          builder: (context, _) {
            final q = _searchQuery.trim().toLowerCase();
            final filtered = _notesService.notes.where((note) {
              if (_onlyLocked && !note.isLocked) return false;
              if (_categoryFilter != null && note.category != _categoryFilter) {
                return false;
              }
              if (q.isEmpty) return true;
              if (note.isLocked) {
                return note.title.toLowerCase().contains(q);
              }
              return note.title.toLowerCase().contains(q) ||
                  note.content.toLowerCase().contains(q) ||
                  note.checklist.any((c) => c.text.toLowerCase().contains(q));
            }).toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                  child: ResponsiveCenter(
                    maxWidth: 760,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const ProcessingBadge(
                              mode: ProcessingMode.local,
                              label: 'TERSIMPAN LOKAL',
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Checklist, kunci PIN privat & ekspor PDF',
                                style: textTheme.bodySmall?.copyWith(
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            hintText: 'Cari catatan...',
                            prefixIcon:
                                const Icon(Icons.search_rounded, size: 20),
                            isDense: true,
                            filled: true,
                            fillColor: palette.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: palette.border),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: const Text('Semua'),
                                selected:
                                    _categoryFilter == null && !_onlyLocked,
                                onSelected: (_) => setState(() {
                                  _categoryFilter = null;
                                  _onlyLocked = false;
                                }),
                              ),
                              const SizedBox(width: 8),
                              for (final cat in NoteCategory.values) ...[
                                ChoiceChip(
                                  label: Text(cat.label),
                                  selected: _categoryFilter == cat,
                                  onSelected: (_) => setState(() {
                                    _categoryFilter = cat;
                                    _onlyLocked = false;
                                  }),
                                ),
                                const SizedBox(width: 8),
                              ],
                              ChoiceChip(
                                avatar: const Icon(Icons.lock_outline, size: 15),
                                label: const Text('Terkunci'),
                                selected: _onlyLocked,
                                onSelected: (_) => setState(() {
                                  _onlyLocked = !_onlyLocked;
                                  if (_onlyLocked) _categoryFilter = null;
                                }),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.article_outlined,
                                  size: 48,
                                  color: palette.textSecondary,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Belum ada catatan',
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Tekan "Catatan Baru" untuk menulis catatan teks, checklist tugas, atau kunci catatan privat dengan PIN.',
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 90),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final note = filtered[index];
                            final accent = _categoryColor(note.category);
                            final doneCount =
                                note.checklist.where((c) => c.done).length;
                            return ResponsiveCenter(
                              maxWidth: 760,
                              child: Card(
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => _openEditor(existing: note),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                  alpha: 0.14,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                note.category.label,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: accent,
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            if (note.isLocked)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  right: 6,
                                                ),
                                                child: Icon(
                                                  Icons.lock_rounded,
                                                  size: 16,
                                                  color: palette.primary,
                                                ),
                                              ),
                                            if (note.isPinned)
                                              Icon(
                                                Icons.push_pin_rounded,
                                                size: 16,
                                                color: palette.secondary,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          note.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: palette.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          note.isLocked
                                              ? 'Catatan terkunci dengan PIN — ketuk untuk membuka.'
                                              : (note.content.isNotEmpty
                                                  ? note.content
                                                  : (note.checklist.isNotEmpty
                                                      ? 'Checklist: $doneCount/${note.checklist.length} selesai'
                                                      : 'Kosong')),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: palette.textSecondary,
                                            fontStyle: note.isLocked
                                                ? FontStyle.italic
                                                : FontStyle.normal,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NoteEditorPage extends StatefulWidget {
  const _NoteEditorPage({
    required this.notesService,
    required this.fileService,
    required this.onEnsurePin,
    this.existing,
  });

  final NotesService notesService;
  final LocalFileService fileService;
  final Future<bool> Function() onEnsurePin;
  final NoteItem? existing;

  @override
  State<_NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<_NoteEditorPage> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  final TextEditingController _newTaskController = TextEditingController();

  late NoteCategory _category;
  late bool _isPinned;
  late bool _isLocked;
  late List<NoteChecklistItem> _checklist;
  bool _isSaving = false;
  bool _isExportingPdf = false;

  @override
  void initState() {
    super.initState();
    final n = widget.existing;
    _titleController = TextEditingController(text: n?.title ?? '');
    _contentController = TextEditingController(text: n?.content ?? '');
    _category = n?.category ?? NoteCategory.umum;
    _isPinned = n?.isPinned ?? false;
    _isLocked = n?.isLocked ?? false;
    _checklist = List<NoteChecklistItem>.from(n?.checklist ?? const []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _newTaskController.dispose();
    super.dispose();
  }

  void _addChecklistItem() {
    final text = _newTaskController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklist.add(NoteChecklistItem(text: text));
      _newTaskController.clear();
    });
  }

  Future<void> _toggleLock() async {
    if (!_isLocked) {
      final hasPin = await widget.onEnsurePin();
      if (!hasPin || !mounted) return;
    }
    setState(() => _isLocked = !_isLocked);
  }

  Future<void> _save({bool popAfter = true}) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.notesService.upsertNote(
        id: widget.existing?.id,
        title: _titleController.text,
        content: _contentController.text,
        category: _category,
        isPinned: _isPinned,
        isLocked: _isLocked,
        checklist: _checklist,
      );
      if (!mounted) return;
      setState(() => _isSaving = false);
      if (popAfter) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan catatan: $e')),
      );
    }
  }

  Future<void> _exportPdf() async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      final savedNote = await widget.notesService.upsertNote(
        id: widget.existing?.id,
        title: _titleController.text,
        content: _contentController.text,
        category: _category,
        isPinned: _isPinned,
        isLocked: _isLocked,
        checklist: _checklist,
      );
      final pdf = await widget.notesService.exportNoteToPdf(
        note: savedNote,
        fileService: widget.fileService,
      );
      if (!mounted) return;
      setState(() => _isExportingPdf = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF tersimpan: ${pdf.fileName} (cek di Riwayat)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isExportingPdf = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal ekspor PDF: $e')),
      );
    }
  }

  Future<void> _deleteNote() async {
    final existing = widget.existing;
    if (existing == null) return;
    await widget.notesService.deleteNote(existing.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Catatan Baru' : 'Edit Catatan'),
        actions: [
          IconButton(
            tooltip: _isPinned ? 'Lepas sematan' : 'Sematkan di atas',
            onPressed: () => setState(() => _isPinned = !_isPinned),
            icon: Icon(
              _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _isPinned ? palette.secondary : null,
            ),
          ),
          IconButton(
            tooltip: _isLocked ? 'Buka kunci PIN' : 'Kunci dengan PIN',
            onPressed: _toggleLock,
            icon: Icon(
              _isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
              color: _isLocked ? palette.primary : null,
            ),
          ),
          if (widget.existing != null)
            IconButton(
              tooltip: 'Hapus catatan',
              onPressed: _deleteNote,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: ResponsiveCenter(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in NoteCategory.values)
                      ChoiceChip(
                        label: Text(cat.label),
                        selected: _category == cat,
                        onSelected: (_) => setState(() => _category = cat),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Judul Catatan',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _contentController,
                  minLines: 6,
                  maxLines: 14,
                  decoration: const InputDecoration(
                    labelText: 'Isi Catatan',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Checklist Tugas (Opsional)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newTaskController,
                        onSubmitted: (_) => _addChecklistItem(),
                        decoration: const InputDecoration(
                          hintText: 'Tambah poin checklist...',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: _addChecklistItem,
                      child: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                if (_checklist.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Card(
                    child: Column(
                      children: [
                        for (int i = 0; i < _checklist.length; i++)
                          CheckboxListTile(
                            value: _checklist[i].done,
                            title: Text(
                              _checklist[i].text,
                              style: TextStyle(
                                decoration: _checklist[i].done
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            secondary: IconButton(
                              onPressed: () =>
                                  setState(() => _checklist.removeAt(i)),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                            onChanged: (val) => setState(() {
                              _checklist[i] =
                                  _checklist[i].copyWith(done: val ?? false);
                            }),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isSaving ? null : _save,
                        icon: const Icon(Icons.save_rounded),
                        label: Text(_isSaving ? 'Menyimpan...' : 'Simpan'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isExportingPdf ? null : _exportPdf,
                        icon: const Icon(Icons.picture_as_pdf_rounded),
                        label: Text(
                          _isExportingPdf ? 'Membuat...' : 'Ekspor PDF',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () async {
                      final combined = [
                        _titleController.text.trim(),
                        _contentController.text.trim(),
                      ].where((s) => s.isNotEmpty).join('\n\n');
                      if (combined.isEmpty) return;
                      await Clipboard.setData(ClipboardData(text: combined));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Catatan disalin ke clipboard.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Salin Isi Catatan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetPinDialog extends StatefulWidget {
  const _SetPinDialog({required this.notesService});
  final NotesService notesService;

  @override
  State<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<_SetPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buat PIN Catatan Privat'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Buat PIN 4–6 angka untuk mengunci catatan penting Anda secara lokal di perangkat ini.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinController,
            obscureText: true,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(
              labelText: 'PIN (4–6 angka)',
              errorText: _errorText,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () async {
            try {
              await widget.notesService.setPin(_pinController.text);
              if (context.mounted) Navigator.of(context).pop(true);
            } on FormatException catch (e) {
              if (mounted) setState(() => _errorText = e.message);
            }
          },
          child: const Text('Simpan PIN'),
        ),
      ],
    );
  }
}

class _UnlockPinDialog extends StatefulWidget {
  const _UnlockPinDialog({required this.notesService});
  final NotesService notesService;

  @override
  State<_UnlockPinDialog> createState() => _UnlockPinDialogState();
}

class _UnlockPinDialogState extends State<_UnlockPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buka Catatan Terkunci'),
      content: TextField(
        controller: _pinController,
        obscureText: true,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        decoration: InputDecoration(
          labelText: 'Masukkan PIN Anda',
          errorText: _errorText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (widget.notesService.verifyPin(_pinController.text)) {
              Navigator.of(context).pop(true);
            } else {
              setState(() => _errorText = 'PIN salah, coba lagi.');
            }
          },
          child: const Text('Buka'),
        ),
      ],
    );
  }
}
