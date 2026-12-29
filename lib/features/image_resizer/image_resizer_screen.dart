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
import 'image_resizer_service.dart';

/// Offline Image Resizer screen with Pas Foto presets, custom WxH, aspect-ratio
/// lock, crop/fit modes, and JPG/PNG/WebP output format selector.
class ImageResizerScreen extends StatefulWidget {
  const ImageResizerScreen({
    super.key,
    this.fileService,
    this.resizerService,
  });

  final LocalFileService? fileService;
  final ImageResizerService? resizerService;

  @override
  State<ImageResizerScreen> createState() => _ImageResizerScreenState();
}

class _ImageResizerScreenState extends State<ImageResizerScreen> {
  late final LocalFileService _fileService;
  late final ImageResizerService _resizerService;

  final TextEditingController _widthController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();

  PickedImageData? _selectedImage;
  ImageResizeResult? _result;

  bool _lockAspectRatio = true;
  bool _updatingFields = false;
  ResizeFitMode _fitMode = ResizeFitMode.coverCrop;
  ResizeOutputFormat _outputFormat = ResizeOutputFormat.jpg;
  double _quality = 90;
  String? _activePresetLabel;

  bool _isPicking = false;
  bool _isResizing = false;
  bool _isSharingOrOpening = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? LocalFileService.platform();
    _resizerService =
        widget.resizerService ?? ImageResizerService(fileService: _fileService);
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_isPicking || _isResizing) return;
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

      _updatingFields = true;
      _widthController.text = (picked.width ?? 1080).toString();
      _heightController.text = (picked.height ?? 1080).toString();
      _updatingFields = false;

      setState(() {
        _selectedImage = picked;
        _result = null;
        _activePresetLabel = null;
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

  void _applyPreset(ImageResizePreset preset) {
    _updatingFields = true;
    _widthController.text = preset.width.toString();
    _heightController.text = preset.height.toString();
    _updatingFields = false;
    setState(() {
      _activePresetLabel = preset.label;
      _lockAspectRatio = false;
      _fitMode = ResizeFitMode.coverCrop;
      _errorMessage = null;
    });
  }

  void _onWidthChanged(String raw) {
    if (_updatingFields) return;
    setState(() => _activePresetLabel = null);
    if (!_lockAspectRatio) return;
    final src = _selectedImage;
    if (src == null || src.width == null || src.height == null || src.width == 0) {
      return;
    }
    final w = int.tryParse(raw.trim());
    if (w == null || w <= 0) return;
    final computedH = (w * src.height! / src.width!).round().clamp(16, 8000);
    _updatingFields = true;
    _heightController.text = computedH.toString();
    _updatingFields = false;
  }

  void _onHeightChanged(String raw) {
    if (_updatingFields) return;
    setState(() => _activePresetLabel = null);
    if (!_lockAspectRatio) return;
    final src = _selectedImage;
    if (src == null || src.width == null || src.height == null || src.height == 0) {
      return;
    }
    final h = int.tryParse(raw.trim());
    if (h == null || h <= 0) return;
    final computedW = (h * src.width! / src.height!).round().clamp(16, 8000);
    _updatingFields = true;
    _widthController.text = computedW.toString();
    _updatingFields = false;
  }

  Future<void> _runResize() async {
    final source = _selectedImage;
    if (source == null || _isResizing) return;

    final w = int.tryParse(_widthController.text.trim());
    final h = int.tryParse(_heightController.text.trim());
    if (w == null || h == null || w < 16 || h < 16 || w > 8000 || h > 8000) {
      setState(() {
        _errorMessage =
            'Masukkan lebar dan tinggi yang valid (16 – 8000 px).';
      });
      return;
    }

    setState(() {
      _isResizing = true;
      _errorMessage = null;
      _infoMessage = null;
      _result = null;
    });

    try {
      final result = await _resizerService.resize(
        source: source,
        targetWidth: w,
        targetHeight: h,
        fitMode: _fitMode,
        outputFormat: _outputFormat,
        quality: _quality.round(),
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _isResizing = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isResizing = false;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isResizing = false;
        _errorMessage = 'Gagal mengubah ukuran gambar: $error';
      });
    }
  }

  Future<void> _openResult() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    final outcome = await _fileService.openOutput(result.outputFile);
    if (!mounted) return;
    setState(() => _isSharingOrOpening = false);
    if (outcome.status != FileOpenStatus.success) {
      setState(() {
        _errorMessage = outcome.message ?? 'Tidak dapat membuka gambar hasil.';
      });
    }
  }

  Future<void> _shareResult() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      await _fileService.shareOutput(result.outputFile);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = 'Gagal membagikan: $error');
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  Future<void> _saveCopyResult() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      final ok = await _fileService.exportCopy(result.outputFile);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download dimulai untuk ${result.fileName}.'
              : 'Salinan gambar berhasil disimpan.';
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
    const tool = ToolCatalog.imageResizer;

    return Scaffold(
      appBar: AppBar(title: const Text('Ubah Ukuran Foto')),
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
                        'Pas foto, resolusi & ubah format 100% offline',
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
                  _buildEmptyPickerCard(context)
                else ...[
                  _buildSourceCard(context, _selectedImage!),
                  const SizedBox(height: 14),
                  _buildResizeControlsCard(context),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isResizing ? null : _runResize,
                      icon: _isResizing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.photo_size_select_large_rounded),
                      label: Text(
                        _isResizing ? 'Memproses...' : 'Ubah Ukuran & Simpan',
                      ),
                    ),
                  ),
                  if (_result != null) ...[
                    const SizedBox(height: 18),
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

  Widget _buildEmptyPickerCard(BuildContext context) {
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
                Icons.photo_size_select_large_rounded,
                size: 32,
                color: palette.secondary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Pilih foto untuk diubah ukurannya',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Tersedia preset Pas Foto 2×3, 3×4, 4×6, rasio media sosial, ukuran pixel bebas, serta konversi ke JPG, PNG, atau WebP.',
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

  Widget _buildSourceCard(BuildContext context, PickedImageData image) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                image.bytes,
                width: 64,
                height: 64,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 12),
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
                  const SizedBox(height: 3),
                  Text(
                    '${image.resolutionLabel} • ${formatBytes(image.sizeBytes)} • ${image.formatLabel}',
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: (_isPicking || _isResizing) ? null : _pickImage,
              tooltip: 'Ganti Foto',
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResizeControlsCard(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Preset Cepat (Pas Foto & Rasio)',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in kImageResizePresets)
                  ChoiceChip(
                    label: Text(preset.label),
                    selected: _activePresetLabel == preset.label,
                    onSelected: _isResizing ? null : (_) => _applyPreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _widthController,
                    enabled: !_isResizing,
                    keyboardType: TextInputType.number,
                    onChanged: _onWidthChanged,
                    decoration: const InputDecoration(
                      labelText: 'Lebar (px)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: IconButton(
                    tooltip: _lockAspectRatio
                        ? 'Rasio terkunci'
                        : 'Rasio bebas',
                    onPressed: _isResizing
                        ? null
                        : () => setState(
                              () => _lockAspectRatio = !_lockAspectRatio,
                            ),
                    icon: Icon(
                      _lockAspectRatio ? Icons.link_rounded : Icons.link_off_rounded,
                      color: _lockAspectRatio
                          ? palette.primary
                          : palette.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _heightController,
                    enabled: !_isResizing,
                    keyboardType: TextInputType.number,
                    onChanged: _onHeightChanged,
                    decoration: const InputDecoration(
                      labelText: 'Tinggi (px)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Mode Penyesuaian',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in ResizeFitMode.values)
                  ChoiceChip(
                    label: Text(mode.label),
                    selected: _fitMode == mode,
                    onSelected: _isResizing
                        ? null
                        : (_) => setState(() => _fitMode = mode),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Format Output',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final fmt in ResizeOutputFormat.values)
                  ChoiceChip(
                    label: Text(fmt.label),
                    selected: _outputFormat == fmt,
                    onSelected: _isResizing
                        ? null
                        : (_) => setState(() => _outputFormat = fmt),
                  ),
              ],
            ),
            if (_outputFormat != ResizeOutputFormat.png) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Kualitas', style: textTheme.bodySmall),
                  Text(
                    '${_quality.round()}%',
                    style: textTheme.labelLarge?.copyWith(
                      color: palette.primary,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _quality,
                min: 30,
                max: 100,
                divisions: 14,
                onChanged: _isResizing
                    ? null
                    : (v) => setState(() => _quality = v),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, ImageResizeResult result) {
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
              title: 'Ukuran Foto Berhasil Diubah',
              message:
                  '${result.originalWidth}×${result.originalHeight} px → ${result.outputWidth}×${result.outputHeight} px (${formatBytes(result.sizeBytes)} • ${result.outputExtension.toUpperCase()})',
            ),
            if (result.formatNote != null) ...[
              const SizedBox(height: 10),
              StatusBanner(
                tone: StatusBannerTone.info,
                message: result.formatNote!,
              ),
            ],
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 200),
                color: palette.surfaceElevated,
                child: Image.memory(result.outputBytes, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              result.fileName,
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            OutputActionsBar(
              onOpen: _openResult,
              onShare: _shareResult,
              onSaveCopy: _saveCopyResult,
              isBusy: _isSharingOrOpening,
            ),
          ],
        ),
      ),
    );
  }
}
