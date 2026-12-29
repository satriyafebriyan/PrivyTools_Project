import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/services/local_file_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_formatters.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/output_actions_bar.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import 'document_scanner_service.dart';

/// Offline Document Scanner screen for KTP, KK, diplomas, and administrative files.
class DocumentScannerScreen extends StatefulWidget {
  const DocumentScannerScreen({
    super.key,
    this.fileService,
    this.scannerService,
  });

  final LocalFileService? fileService;
  final DocumentScannerService? scannerService;

  @override
  State<DocumentScannerScreen> createState() => _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends State<DocumentScannerScreen> {
  late final LocalFileService _fileService;
  late final DocumentScannerService _scannerService;

  final TextEditingController _fileNameController = TextEditingController();
  final List<PickedImageData> _galleryPages = [];

  DocumentScanFilter _filter = DocumentScanFilter.blackAndWhite;
  DocumentScanResult? _result;

  bool _isBusy = false;
  bool _isSharingOrOpening = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? LocalFileService.platform();
    _scannerService = widget.scannerService ??
        DocumentScannerService(fileService: _fileService);
  }

  @override
  void dispose() {
    _fileNameController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _scanWithCamera() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final result = await _scannerService.scanWithNativeCamera(
        customFileName: _fileNameController.text,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _isBusy = false;
      });
    } on DocumentScanCancelledException {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _infoMessage = 'Pemindaian dokumen dibatalkan.';
      });
    } on DocumentScannerUnavailableException catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = 'Gagal memindai dokumen: $error';
      });
    }
  }

  Future<void> _pickGalleryDocuments() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final batch = await _fileService.pickMultipleImages();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        if (batch.picked.isNotEmpty) {
          _galleryPages.addAll(batch.picked);
          _result = null;
        }
        if (batch.skippedNames.isNotEmpty) {
          _errorMessage =
              'Beberapa file tidak didukung dilewati: ${batch.skippedNames.join(', ')}.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = 'Gagal memilih foto: $error';
      });
    }
  }

  Future<void> _exportGalleryPdf() async {
    if (_galleryPages.isEmpty || _isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final result = await _scannerService.exportGalleryPagesToPdf(
        pages: List.unmodifiable(_galleryPages),
        filter: _filter,
        customFileName: _fileNameController.text,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _isBusy = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = 'Gagal membuat PDF hasil scan: $error';
      });
    }
  }

  Future<void> _openPdf() async {
    final res = _result;
    if (res == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    final outcome = await _fileService.openOutput(res.outputFile);
    if (!mounted) return;
    setState(() => _isSharingOrOpening = false);
    if (outcome.status != FileOpenStatus.success) {
      setState(() {
        _errorMessage = outcome.message ?? 'Tidak dapat membuka file PDF.';
      });
    }
  }

  Future<void> _sharePdf() async {
    final res = _result;
    if (res == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      await _fileService.shareOutput(res.outputFile);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = 'Gagal membagikan PDF: $error');
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  Future<void> _saveCopyPdf() async {
    final res = _result;
    if (res == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      final ok = await _fileService.exportCopy(res.outputFile);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download dimulai untuk ${res.fileName}.'
              : 'Salinan PDF berhasil disimpan.';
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
    const tool = ToolCatalog.documentScanner;

    return Scaffold(
      appBar: AppBar(title: const Text('Scan Dokumen')),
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
                        'KTP, KK, ijazah & berkas ke PDF 100% offline',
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

                // Primary native ML Kit camera scanner card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: palette.primaryContainer,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                Icons.document_scanner_rounded,
                                color: palette.primary,
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Scan Otomatis (Kamera AI)',
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Auto-crop, luruskan perspektif, filter B&W & multi-halaman PDF',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _fileNameController,
                          enabled: !_isBusy,
                          decoration: const InputDecoration(
                            labelText: 'Nama file PDF (opsional)',
                            hintText: 'Contoh: ktp_kk_ijasah',
                            prefixIcon: Icon(Icons.edit_outlined),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _isBusy ? null : _scanWithCamera,
                            icon: _isBusy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.camera_alt_rounded),
                            label: Text(
                              _isBusy
                                  ? 'Memproses...'
                                  : 'Mulai Scan Kamera (Auto Crop)',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Gallery filter & PDF export card (works everywhere offline)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scan & Filter dari Galeri',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Sudah punya foto dokumen di galeri? Terapkan filter dokumen hitam-putih / tajam lalu ekspor jadi PDF.',
                          style: textTheme.bodySmall?.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final f in DocumentScanFilter.values)
                              ChoiceChip(
                                label: Text(f.label),
                                selected: _filter == f,
                                onSelected: _isBusy
                                    ? null
                                    : (_) => setState(() => _filter = f),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _isBusy ? null : _pickGalleryDocuments,
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 18,
                              ),
                              label: Text(
                                _galleryPages.isEmpty
                                    ? 'Pilih Foto Dokumen'
                                    : 'Tambah Halaman (${_galleryPages.length})',
                              ),
                            ),
                            if (_galleryPages.isNotEmpty)
                              TextButton.icon(
                                onPressed: _isBusy
                                    ? null
                                    : () => setState(() {
                                          _galleryPages.clear();
                                          _result = null;
                                        }),
                                icon: const Icon(Icons.delete_outline, size: 18),
                                label: const Text('Hapus Semua'),
                              ),
                          ],
                        ),
                        if (_galleryPages.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 82,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _galleryPages.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, index) {
                                final p = _galleryPages[index];
                                return Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.memory(
                                        p.bytes,
                                        width: 68,
                                        height: 82,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    Positioned(
                                      top: 2,
                                      right: 2,
                                      child: GestureDetector(
                                        onTap: () => setState(
                                          () => _galleryPages.removeAt(index),
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: const BoxDecoration(
                                            color: Colors.black54,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.close,
                                            size: 13,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              onPressed: _isBusy ? null : _exportGalleryPdf,
                              icon: const Icon(Icons.picture_as_pdf_rounded),
                              label: Text(
                                'Ekspor ${_galleryPages.length} Halaman ke PDF',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                if (_result != null) ...[
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusBanner(
                            tone: StatusBannerTone.success,
                            title: 'PDF Hasil Scan Siap',
                            message:
                                '${_result!.fileName} • ${_result!.pageCount} halaman (${formatBytes(_result!.sizeBytes)})',
                          ),
                          const SizedBox(height: 14),
                          OutputActionsBar(
                            onOpen: _openPdf,
                            onShare: _sharePdf,
                            onSaveCopy: _saveCopyPdf,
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
}
