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
import 'image_to_pdf_service.dart';

/// Image to PDF screen allowing multi-image selection, reordering, and local PDF export.
class ImageToPdfScreen extends StatefulWidget {
  const ImageToPdfScreen({
    super.key,
    this._fileService,
    this._pdfService,
  });

  final LocalFileService? _fileService;
  final ImageToPdfService? _pdfService;

  @override
  State<ImageToPdfScreen> createState() => _ImageToPdfScreenState();
}

class _ImageToPdfScreenState extends State<ImageToPdfScreen> {
  late final LocalFileService _fileService;
  late final ImageToPdfService _pdfService;

  final TextEditingController _fileNameController = TextEditingController();
  final List<PickedImageData> _selectedImages = [];

  PdfPagePreset _pagePreset = PdfPagePreset.a4;
  PdfMarginPreset _marginPreset = PdfMarginPreset.standard;
  ImageToPdfResult? _result;

  bool _isPicking = false;
  bool _isGenerating = false;
  bool _isSharingOrOpening = false;
  String? _progressMessage;
  String? _errorMessage;
  String? _infoMessage;

  ImageToPdfCancellationToken? _cancellationToken;

  @override
  void initState() {
    super.initState();
    _fileService = widget._fileService ?? LocalFileService.platform();
    _pdfService =
        widget._pdfService ?? ImageToPdfService(fileService: _fileService);
  }

  @override
  void dispose() {
    _cancellationToken?.cancel();
    _fileNameController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_isPicking || _isGenerating) return;
    setState(() {
      _isPicking = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final batch = await _fileService.pickMultipleImages();
      if (!mounted) return;

      if (batch.wasCancelled) {
        setState(() => _isPicking = false);
        return;
      }

      setState(() {
        _isPicking = false;
        if (batch.picked.isNotEmpty) {
          _selectedImages.addAll(batch.picked);
          _result = null;
        }
        if (batch.skippedNames.isNotEmpty) {
          _errorMessage =
              'Skipped unsupported or unreadable file(s): ${batch.skippedNames.join(', ')}.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPicking = false;
        _errorMessage = 'Failed to pick images: $error';
      });
    }
  }

  void _reorderImage(int oldIndex, int newIndex) {
    if (_isGenerating) return;
    setState(() {
      final item = _selectedImages.removeAt(oldIndex);
      _selectedImages.insert(newIndex, item);
      _result = null;
    });
  }

  void _moveImage(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _selectedImages.length || _isGenerating) return;
    setState(() {
      final item = _selectedImages.removeAt(index);
      _selectedImages.insert(target, item);
      _result = null;
    });
  }

  void _removeImage(int index) {
    if (_isGenerating) return;
    setState(() {
      _selectedImages.removeAt(index);
      _result = null;
    });
  }

  void _clearAll() {
    if (_isGenerating) return;
    setState(() {
      _selectedImages.clear();
      _result = null;
      _errorMessage = null;
      _infoMessage = null;
    });
    _fileService.clearTemporaryFiles();
  }

  Future<void> _generatePdf() async {
    if (_selectedImages.isEmpty || _isGenerating) return;

    final token = ImageToPdfCancellationToken();
    _cancellationToken = token;

    setState(() {
      _isGenerating = true;
      _errorMessage = null;
      _infoMessage = null;
      _progressMessage = 'Preparing PDF document...';
    });

    try {
      final result = await _pdfService.createPdf(
        images: List.unmodifiable(_selectedImages),
        pagePreset: _pagePreset,
        marginPreset: _marginPreset,
        customFileName: _fileNameController.text,
        cancellationToken: token,
        onProgress: (current, total, name) {
          if (mounted) {
            setState(() {
              _progressMessage = 'Adding page $current of $total ($name)...';
            });
          }
        },
      );

      if (!mounted) return;
      setState(() {
        _result = result;
        _isGenerating = false;
        _progressMessage = null;
      });
    } on ImageToPdfCancelledException {
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _progressMessage = null;
        _infoMessage = 'PDF creation cancelled. No PDF file was saved.';
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _progressMessage = null;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _progressMessage = null;
        _errorMessage = 'Failed to generate PDF: $error';
      });
    }
  }

  void _cancelGeneration() {
    _cancellationToken?.cancel();
  }

  Future<void> _openPdf() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);

    final outcome = await _fileService.openOutput(result.outputFile);
    if (!mounted) return;

    setState(() => _isSharingOrOpening = false);
    if (outcome.status != FileOpenStatus.success) {
      setState(() {
        _errorMessage = switch (outcome.status) {
          FileOpenStatus.noAppFound =>
            'No installed PDF viewer app was found on this device.',
          FileOpenStatus.permissionDenied =>
            'Permission denied while opening the PDF file.',
          _ => outcome.message ?? 'Could not open the generated PDF.',
        };
      });
    }
  }

  Future<void> _sharePdf() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      await _fileService.shareOutput(result.outputFile);
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not share PDF: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSharingOrOpening = false);
      }
    }
  }

  Future<void> _saveCopyPdf() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      final saved = await _fileService.exportCopy(result.outputFile);
      if (!mounted) return;
      if (saved) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download started for ${result.fileName}.'
              : 'Saved a PDF copy to your chosen device location.';
          _errorMessage = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to save PDF copy: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSharingOrOpening = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final tool = ToolCatalog.imageToPdf;
    final totalBytes = _selectedImages.fold<int>(
      0,
      (sum, item) => sum + item.sizeBytes,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(tool.title),
        actions: [
          if (_selectedImages.isNotEmpty)
            TextButton(
              onPressed: _isGenerating ? null : _clearAll,
              child: const Text('Clear'),
            ),
        ],
      ),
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
                        kIsWeb
                            ? 'Merged locally in your browser'
                            : 'Merged offline on your device',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (_errorMessage != null) ...[
                  StatusBanner(
                    tone: StatusBannerTone.error,
                    title: 'Notice',
                    message: _errorMessage!,
                  ),
                  const SizedBox(height: 16),
                ],

                if (_infoMessage != null) ...[
                  StatusBanner(
                    tone: StatusBannerTone.info,
                    message: _infoMessage!,
                  ),
                  const SizedBox(height: 16),
                ],

                if (_selectedImages.isEmpty)
                  _buildEmptyState(context)
                else ...[
                  _buildSelectedListCard(context, totalBytes),
                  const SizedBox(height: 16),
                  _buildPdfOptionsCard(context),
                  const SizedBox(height: 16),
                  if (_isGenerating)
                    _buildProgressCard(context)
                  else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _generatePdf,
                        icon: const Icon(Icons.picture_as_pdf_rounded),
                        label: Text(
                          'Create PDF (${_selectedImages.length} ${_selectedImages.length == 1 ? 'page' : 'pages'})',
                        ),
                      ),
                    ),
                  if (_result != null) ...[
                    const SizedBox(height: 20),
                    _buildResultCard(context, _result!),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: palette.secondaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.collections_outlined,
                size: 34,
                color: palette.secondary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Select one or more images',
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Supports JPG, PNG, and WebP. Arrange page order before merging into a single local PDF.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _isPicking ? null : _pickImages,
              icon: _isPicking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_isPicking ? 'Opening Picker...' : 'Choose Images'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedListCard(BuildContext context, int totalBytes) {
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
                        'Selected Images (${_selectedImages.length})',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Total input size: ${formatBytes(totalBytes)} • Drag or use arrows to reorder',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: _isPicking || _isGenerating ? null : _pickImages,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _selectedImages.length,
              onReorderItem: _reorderImage,
              itemBuilder: (context, index) {
                final item = _selectedImages[index];
                return Container(
                  key: ValueKey('${item.name}_${item.sizeBytes}_$index'),
                  margin: EdgeInsets.only(
                    bottom: index < _selectedImages.length - 1 ? 10 : 0,
                  ),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: palette.textSecondary,
                            size: 20,
                          ),
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          item.bytes,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 52,
                            height: 52,
                            color: palette.surface,
                            child: const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Page ${index + 1} • ${item.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${item.formatLabel} • ${formatBytes(item.sizeBytes)} • ${item.resolutionLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Move up',
                        visualDensity: VisualDensity.compact,
                        onPressed: index == 0 || _isGenerating
                            ? null
                            : () => _moveImage(index, -1),
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Move down',
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            index == _selectedImages.length - 1 || _isGenerating
                                ? null
                                : () => _moveImage(index, 1),
                        icon:
                            const Icon(Icons.arrow_downward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Remove image',
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            _isGenerating ? null : () => _removeImage(index),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfOptionsCard(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('PDF Settings', style: textTheme.titleMedium),
            const SizedBox(height: 12),
            Text(
              'Page Size',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in PdfPagePreset.values)
                  ChoiceChip(
                    label: Text(preset.label),
                    selected: _pagePreset == preset,
                    onSelected: _isGenerating
                        ? null
                        : (_) => setState(() => _pagePreset = preset),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Page Margin',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final margin in PdfMarginPreset.values)
                  ChoiceChip(
                    label: Text(margin.label),
                    selected: _marginPreset == margin,
                    onSelected: _isGenerating
                        ? null
                        : (_) => setState(() => _marginPreset = margin),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _fileNameController,
              enabled: !_isGenerating,
              decoration: const InputDecoration(
                labelText: 'Output PDF name (optional)',
                hintText: 'e.g. scanned_receipts',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressCard(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _progressMessage ?? 'Generating PDF...',
                    style: textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: _cancelGeneration,
                  child: const Text('Cancel'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, ImageToPdfResult result) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBanner(
              tone: StatusBannerTone.success,
              title: 'PDF created locally',
              message:
                  '${result.fileName} (${result.pageCount} ${result.pageCount == 1 ? 'page' : 'pages'}, ${formatBytes(result.sizeBytes)})',
            ),
            const SizedBox(height: 12),
            Text(
              kIsWeb ? 'Output status:' : 'Saved location:',
              style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 2),
            Text(
              result.outputFile.locationLabel,
              style: textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 16),
            OutputActionsBar(
              isBusy: _isSharingOrOpening,
              onOpen: _openPdf,
              onShare: _sharePdf,
              onSaveCopy: _saveCopyPdf,
            ),
          ],
        ),
      ),
    );
  }
}
