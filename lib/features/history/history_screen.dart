import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_formatters.dart';
import '../../shared/widgets/responsive_center.dart';
import 'history_file_helper.dart';
import 'history_service.dart';

/// Persistent History screen showing recently used tools and generated outputs.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    this.historyService,
  });

  final HistoryService? historyService;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final HistoryService _historyService;
  String _selectedFilter = 'all';

  static const List<({String key, String label})> _filters = [
    (key: 'all', label: 'Semua'),
    (key: 'scanner', label: 'Scan'),
    (key: 'ocr', label: 'OCR'),
    (key: 'compressor', label: 'Kompres'),
    (key: 'pdf', label: 'PDF'),
    (key: 'background', label: 'Background'),
    (key: 'resizer', label: 'Ukuran'),
    (key: 'qr', label: 'QR'),
    (key: 'notes', label: 'Catatan'),
  ];

  @override
  void initState() {
    super.initState();
    _historyService = widget.historyService ?? HistoryService.instance;
    _historyService.load();
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Semua Riwayat?'),
        content: const Text(
          'Daftar riwayat akan dibersihkan. File asli yang sudah disimpan di HP Anda tidak akan terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _historyService.clearAll();
    }
  }

  Future<void> _openEntry(HistoryEntry entry) async {
    final path = entry.localPath;
    if (path == null || path.isEmpty) {
      _showSnack('File ini tidak memiliki lokasi lokal yang dapat dibuka.');
      return;
    }
    final exists = await checkLocalFileExists(path);
    if (!exists) {
      _showSnack('File sudah dipindahkan atau dihapus dari perangkat.');
      return;
    }
    final err = await openLocalPath(path);
    if (err != null && mounted) _showSnack(err);
  }

  Future<void> _shareEntry(HistoryEntry entry) async {
    final path = entry.localPath;
    if (path == null || path.isEmpty) {
      _showSnack('File lokal tidak ditemukan untuk dibagikan.');
      return;
    }
    final exists = await checkLocalFileExists(path);
    if (!exists) {
      _showSnack('File sudah dipindahkan atau dihapus dari perangkat.');
      return;
    }
    try {
      await shareLocalPath(path, entry.fileName, entry.mimeType);
    } catch (e) {
      _showSnack('Gagal membagikan file: $e');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: _historyService,
      builder: (context, _) {
        final allEntries = _historyService.entries;
        final filtered = _selectedFilter == 'all'
            ? allEntries
            : allEntries.where((e) => e.toolKey == _selectedFilter).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('Riwayat'),
            actions: [
              if (allEntries.isNotEmpty)
                IconButton(
                  tooltip: 'Hapus semua riwayat',
                  onPressed: _confirmClearAll,
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
            ],
          ),
          body: SafeArea(
            child: allEntries.isEmpty
                ? _buildEmptyState(context, palette, textTheme)
                : Column(
                    children: [
                      SizedBox(
                        height: 46,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          scrollDirection: Axis.horizontal,
                          itemCount: _filters.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final f = _filters[index];
                            return ChoiceChip(
                              label: Text(f.label),
                              selected: _selectedFilter == f.key,
                              onSelected: (_) =>
                                  setState(() => _selectedFilter = f.key),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  'Belum ada riwayat pada kategori ini.',
                                  style: textTheme.bodyMedium,
                                ),
                              )
                            : ListView.separated(
                                padding:
                                    const EdgeInsets.fromLTRB(18, 6, 18, 28),
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final entry = filtered[index];
                                  return ResponsiveCenter(
                                    maxWidth: 760,
                                    child: _HistoryItemCard(
                                      entry: entry,
                                      onOpen: () => _openEntry(entry),
                                      onShare: () => _shareEntry(entry),
                                      onDelete: () =>
                                          _historyService.removeById(entry.id),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    AppPalette palette,
    TextTheme textTheme,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight - 48 > 0
                  ? constraints.maxHeight - 48
                  : 0,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: palette.surfaceElevated,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: palette.border),
                      ),
                      child: Icon(
                        Icons.history_rounded,
                        size: 36,
                        color: palette.primary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      AppConstants.emptyHistoryMessage,
                      textAlign: TextAlign.center,
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Hasil dari semua alat (Kompres, PDF, Background, Ukuran, OCR, Scan, QR, dan Catatan PDF) akan otomatis tersimpan di sini.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HistoryItemCard extends StatelessWidget {
  const _HistoryItemCard({
    required this.entry,
    required this.onOpen,
    required this.onShare,
    required this.onDelete,
  });

  final HistoryEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onShare;
  final VoidCallback onDelete;

  IconData _iconForTool(String key) {
    return switch (key) {
      'compressor' => Icons.compress_rounded,
      'pdf' => Icons.picture_as_pdf_rounded,
      'background' => Icons.auto_fix_high_rounded,
      'resizer' => Icons.photo_size_select_large_rounded,
      'ocr' => Icons.text_fields_rounded,
      'scanner' => Icons.document_scanner_rounded,
      'qr' => Icons.qr_code_2_rounded,
      'notes' => Icons.article_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} • $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _iconForTool(entry.toolKey),
                    color: palette.primary,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${entry.toolLabel} • ${formatBytes(entry.sizeBytes)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatDate(entry.createdAt),
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus dari riwayat',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Buka'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onShare,
                    icon: const Icon(Icons.share_outlined, size: 16),
                    label: const Text('Bagikan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
