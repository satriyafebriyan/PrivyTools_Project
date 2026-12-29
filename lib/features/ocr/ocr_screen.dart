import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/local_file_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_formatters.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/output_actions_bar.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import '../notes/notes_service.dart';
import 'ocr_service.dart';

/// Offline OCR (Image to Text) screen powered by Google ML Kit on Android.
class OcrScreen extends StatefulWidget {
  const OcrScreen({
    super.key,
    this.fileService,
    this.ocrService,
  });

  final LocalFileService? fileService;
  final OcrService? ocrService;

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  late final LocalFileService _fileService;
  late final OcrService _ocrService;

  final TextEditingController _textController = TextEditingController();

  PickedImageData? _selectedImage;
  OcrExtractionResult? _result;
  SavedOutputFile? _savedTextFile;

  bool _isPicking = false;
  bool _isScanning = false;
  bool _isSaving = false;
  bool _isSharingOrOpening = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? LocalFileService.platform();
    _ocrService = widget.ocrService ?? OcrService(fileService: _fileService);
  }

  @override
  void dispose() {
    _textController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_isPicking || _isScanning) return;
    setState(() {
      _isPicking = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final picked = await _fileService.pickSingleImage();
      if (!mounted) return;
      if (picked == null) {
        setState(() => _isPicking = false);
        return;
      }
      setState(() {
        _selectedImage = picked;
        _result = null;
        _savedTextFile = null;
        _textController.clear();
        _isPicking = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isPicking = false;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPicking = false;
        _errorMessage = 'Gagal membuka gambar: $error';
      });
    }
  }

  Future<void> _extractText() async {
    final image = _selectedImage;
    if (image == null || _isScanning) return;

    setState(() {
      _isScanning = true;
      _errorMessage = null;
      _infoMessage = null;
      _savedTextFile = null;
    });

    try {
      final result = await _ocrService.extractText(image);
      if (!mounted) return;
      _textController.text = result.text;
      setState(() {
        _result = result;
        _isScanning = false;
        if (result.isEmpty) {
          _infoMessage =
              'Tidak ada teks yang terdeteksi pada gambar ini. Pastikan foto terang dan tulisan fokus.';
        }
      });
    } on OcrUnavailableException catch (error) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _errorMessage = error.message;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _errorMessage = 'Gagal membaca teks: $error';
      });
    }
  }

  Future<void> _copyText() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() {
      _infoMessage = 'Teks berhasil disalin ke clipboard.';
      _errorMessage = null;
    });
  }

  Future<void> _saveToNotes() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    await NotesService.instance.upsertNote(
      title: 'OCR: ${_selectedImage?.name ?? 'Dokumen'}',
      content: text,
      category: NoteCategory.kuliah,
    );
    if (!mounted) return;
    setState(() {
      _infoMessage = 'Teks berhasil disimpan ke menu Note / Catatan.';
      _errorMessage = null;
    });
  }

  Future<void> _saveTxt() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSaving) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final saved = await _ocrService.saveTextFile(
        text: text,
        sourceName: _selectedImage?.name ?? 'dokumen_ocr',
      );
      if (!mounted) return;
      setState(() {
        _savedTextFile = saved;
        _isSaving = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'Gagal menyimpan file .txt: $error';
      });
    }
  }

  Future<void> _openSaved() async {
    final saved = _savedTextFile;
    if (saved == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    final outcome = await _fileService.openOutput(saved);
    if (!mounted) return;
    setState(() => _isSharingOrOpening = false);
    if (outcome.status != FileOpenStatus.success) {
      setState(() {
        _errorMessage = outcome.message ?? 'Tidak dapat membuka file .txt.';
      });
    }
  }

  Future<void> _shareSaved() async {
    final saved = _savedTextFile;
    if (saved == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      await _fileService.shareOutput(saved);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = 'Gagal membagikan: $error');
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  Future<void> _exportSaved() async {
    final saved = _savedTextFile;
    if (saved == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      final ok = await _fileService.exportCopy(saved);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download dimulai untuk ${saved.fileName}.'
              : 'Salinan file .txt berhasil disimpan.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _errorMessage = 'Gagal menyimpan salinan: $error');
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    const tool = ToolCatalog.ocrText;

    return Scaffold(
      appBar: AppBar(title: const Text('Foto ke Teks (OCR)')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: ResponsiveCenter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProcessingBadge(
                      mode: tool.processingMode,
                      label: tool.processingLabel,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'AI ML Kit 100% offline — buku, slide & dokumen',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (_errorMessage != null) ...[
                  StatusBanner(
                    tone: StatusBannerTone.error,
                    title: 'Perhatian',
                    message: _errorMessage!,
                  ),
                  const SizedBox(height: 14),
                ],
                if (_infoMessage != null) ...[
                  StatusBanner(
                    tone: StatusBannerTone.info,
                    message: _infoMessage!,
                  ),
                  const SizedBox(height: 14),
                ],

                if (_selectedImage == null)
                  _buildEmptyCard(context)
                else ...[
                  _buildImagePreviewCard(context, _selectedImage!),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isScanning ? null : _extractText,
                      icon: _isScanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.text_fields_rounded),
                      label: Text(
                        _isScanning
                            ? 'Membaca teks...'
                            : (_result == null
                                ? 'Ekstrak Teks (Offline)'
                                : 'Scan Ulang Teks'),
                      ),
                    ),
                  ),
                ],

                if (_result != null) ...[
                  const SizedBox(height: 16),
                  _buildResultCard(context, _result!),
                ],

                if (_savedTextFile != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusBanner(
                            tone: StatusBannerTone.success,
                            title: 'File Teks Tersimpan',
                            message:
                                '${_savedTextFile!.fileName} (${formatBytes(_savedTextFile!.sizeBytes)})',
                          ),
                          const SizedBox(height: 12),
                          OutputActionsBar(
                            onOpen: _openSaved,
                            onShare: _shareSaved,
                            onSaveCopy: _exportSaved,
                            isBusy: _isSharingOrOpening,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyCard(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: palette.secondaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.text_fields_rounded,
                size: 32,
                color: palette.secondary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Ambil teks dari foto dokumen',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Pilih foto catatan, materi kuliah, struk, atau dokumen cetak untuk langsung disalin teksnya secara 100% offline.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isPicking ? null : _pickImage,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_isPicking ? 'Membuka...' : 'Pilih Foto'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreviewCard(BuildContext context, PickedImageData image) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        image.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${image.resolutionLabel} • ${formatBytes(image.sizeBytes)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: (_isPicking || _isScanning) ? null : _pickImage,
                  tooltip: 'Ganti Foto',
                  icon: const Icon(Icons.swap_horiz_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 200),
                color: palette.surfaceElevated,
                child: Image.memory(image.bytes, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, OcrExtractionResult result) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hasil Teks (Dapat Diedit)',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _StatBadge(label: '${result.wordCount} kata'),
                _StatBadge(label: '${result.lineCount} baris'),
                _StatBadge(label: '${result.charCount} karakter'),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _textController,
              maxLines: 9,
              minLines: 4,
              decoration: InputDecoration(
                hintText: 'Teks hasil OCR akan muncul di sini...',
                filled: true,
                fillColor: palette.surfaceElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: palette.border),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _copyText,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Salin Teks'),
                ),
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _saveTxt,
                  icon: const Icon(Icons.save_alt_rounded, size: 18),
                  label: Text(_isSaving ? 'Menyimpan...' : 'Simpan .TXT'),
                ),
                OutlinedButton.icon(
                  onPressed: _saveToNotes,
                  icon: const Icon(Icons.article_outlined, size: 18),
                  label: const Text('Simpan ke Catatan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
      ),
    );
  }
}
