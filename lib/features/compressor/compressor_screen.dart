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
import 'compressor_service.dart';

class _TargetPreset {
  const _TargetPreset({required this.label, required this.bytes});
  final String label;
  final int? bytes;
}

/// Image Compressor screen with local processing, target size, and quality controls.
class CompressorScreen extends StatefulWidget {
  const CompressorScreen({
    super.key,
    this._fileService,
    this._compressorService,
  });

  final LocalFileService? _fileService;
  final ImageCompressorService? _compressorService;

  @override
  State<CompressorScreen> createState() => _CompressorScreenState();
}

class _CompressorScreenState extends State<CompressorScreen> {
  static const List<_TargetPreset> _targetPresets = [
    _TargetPreset(label: 'No Target', bytes: null),
    _TargetPreset(label: '500 KB', bytes: 500 * 1024),
    _TargetPreset(label: '1 MB', bytes: 1024 * 1024),
    _TargetPreset(label: '2 MB', bytes: 2 * 1024 * 1024),
    _TargetPreset(label: '5 MB', bytes: 5 * 1024 * 1024),
  ];

  late final LocalFileService _fileService;
  late final ImageCompressorService _compressorService;

  final TextEditingController _customMbController = TextEditingController();

  PickedImageData? _selectedImage;
  CompressionResult? _result;

  int? _selectedTargetBytes = 2 * 1024 * 1024;
  bool _useCustomTarget = false;
  double _quality = 80;
  CompressionOutputFormat _outputFormat = CompressionOutputFormat.auto;

  bool _isPicking = false;
  bool _isCompressing = false;
  bool _isSharingOrOpening = false;
  String? _progressMessage;
  String? _errorMessage;
  String? _infoMessage;

  CompressionCancellationToken? _cancellationToken;

  @override
  void initState() {
    super.initState();
    _fileService = widget._fileService ?? LocalFileService.platform();
    _compressorService = widget._compressorService ??
        ImageCompressorService(fileService: _fileService);
  }

  @override
  void dispose() {
    _cancellationToken?.cancel();
    _customMbController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_isPicking || _isCompressing) return;
    setState(() {
      _isPicking = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final picked = await _fileService.pickSingleImage();
      if (!mounted) return;
      if (picked == null) {
        setState(() {
          _isPicking = false;
        });
        return;
      }

      setState(() {
        _selectedImage = picked;
        _result = null;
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
        _errorMessage = 'Failed to read image: $error';
      });
    }
  }

  int? _resolveEffectiveTargetBytes() {
    if (!_useCustomTarget) return _selectedTargetBytes;
    final parsed = double.tryParse(_customMbController.text.trim());
    if (parsed == null || parsed <= 0) return null;
    return (parsed * 1024 * 1024).round();
  }

  Future<void> _compressImage() async {
    final source = _selectedImage;
    if (source == null || _isCompressing) return;

    if (_useCustomTarget) {
      final customValue = double.tryParse(_customMbController.text.trim());
      if (customValue == null || customValue <= 0) {
        setState(() {
          _errorMessage =
              'Enter a valid positive target size in MB (for example, 1.5).';
        });
        return;
      }
    }

    final token = CompressionCancellationToken();
    _cancellationToken = token;

    setState(() {
      _isCompressing = true;
      _errorMessage = null;
      _infoMessage = null;
      _progressMessage = 'Preparing local compression...';
    });

    try {
      final result = await _compressorService.compress(
        CompressionRequest(
          source: source,
          quality: _quality.round(),
          targetBytes: _resolveEffectiveTargetBytes(),
          outputFormat: _outputFormat,
        ),
        cancellationToken: token,
        onProgress: (status) {
          if (mounted) {
            setState(() => _progressMessage = status);
          }
        },
      );

      if (!mounted) return;
      setState(() {
        _result = result;
        _isCompressing = false;
        _progressMessage = null;
      });
    } on CompressionCancelledException {
      if (!mounted) return;
      setState(() {
        _isCompressing = false;
        _progressMessage = null;
        _infoMessage = 'Compression cancelled. No compressed file was saved.';
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isCompressing = false;
        _progressMessage = null;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isCompressing = false;
        _progressMessage = null;
        _errorMessage = 'Compression failed: $error';
      });
    }
  }

  void _cancelCompression() {
    _cancellationToken?.cancel();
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
        _errorMessage = switch (outcome.status) {
          FileOpenStatus.noAppFound =>
            'No installed app was found to open this image.',
          FileOpenStatus.permissionDenied =>
            'Permission denied while opening the image.',
          _ => outcome.message ?? 'Could not open the compressed image.',
        };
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
      if (mounted) {
        setState(() => _errorMessage = 'Could not share file: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSharingOrOpening = false);
      }
    }
  }

  Future<void> _saveCopyResult() async {
    final result = _result;
    if (result == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);

    try {
      final saved = await _fileService.exportCopy(result.outputFile);
      if (!mounted) return;
      if (saved) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download started for ${result.outputFileName}.'
              : 'Saved a copy to your chosen device location.';
          _errorMessage = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to save copy: $error');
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
    final tool = ToolCatalog.imageCompressor;
    final effectiveExtension = _selectedImage == null
        ? null
        : _outputFormat.resolveExtension(_selectedImage!.extension);

    return Scaffold(
      appBar: AppBar(
        title: Text(tool.title),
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
                            ? 'Runs locally in your browser'
                            : 'Runs offline on your device',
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
                    title: 'Unable to complete action',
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

                if (_selectedImage == null)
                  _buildEmptyState(context)
                else ...[
                  _buildSourcePreviewCard(context, _selectedImage!),
                  const SizedBox(height: 16),
                  _buildSettingsCard(context, effectiveExtension),
                  const SizedBox(height: 16),
                  if (_isCompressing) _buildProgressCard(context),
                  if (!_isCompressing) ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _compressImage,
                        icon: const Icon(Icons.compress_rounded),
                        label: const Text('Compress Image Locally'),
                      ),
                    ),
                  ],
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
                Icons.add_photo_alternate_outlined,
                size: 34,
                color: palette.secondary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Select an image to compress',
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Supports JPG, PNG, and WebP. All compression happens locally without uploading your photos.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _isPicking ? null : _pickImage,
              icon: _isPicking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.photo_library_outlined),
              label: Text(_isPicking ? 'Opening Picker...' : 'Choose Image'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourcePreviewCard(BuildContext context, PickedImageData image) {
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
                Text(
                  'Selected Image',
                  style: textTheme.titleMedium,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _isCompressing || _isPicking ? null : _pickImage,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Change'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 220),
                color: palette.surfaceElevated,
                child: Image.memory(
                  image.bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Icon(Icons.broken_image_outlined, size: 42),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              image.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _MetaChip(label: 'Format', value: image.formatLabel),
                _MetaChip(
                  label: 'Original Size',
                  value: formatBytes(image.sizeBytes),
                ),
                _MetaChip(label: 'Resolution', value: image.resolutionLabel),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsCard(BuildContext context, String? effectiveExtension) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Compression Settings', style: textTheme.titleMedium),
            const SizedBox(height: 14),
            Text(
              'Target File Size (best effort)',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _targetPresets)
                  ChoiceChip(
                    label: Text(preset.label),
                    selected:
                        !_useCustomTarget && _selectedTargetBytes == preset.bytes,
                    onSelected: _isCompressing
                        ? null
                        : (_) {
                            setState(() {
                              _useCustomTarget = false;
                              _selectedTargetBytes = preset.bytes;
                            });
                          },
                  ),
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _useCustomTarget,
                  onSelected: _isCompressing
                      ? null
                      : (_) {
                          setState(() => _useCustomTarget = true);
                        },
                ),
              ],
            ),
            if (_useCustomTarget) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _customMbController,
                enabled: !_isCompressing,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Custom target size (MB)',
                  hintText: 'e.g. 1.5',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Compression Quality',
                  style: textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${_quality.round()}%',
                  style: textTheme.titleSmall?.copyWith(
                    color: palette.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Slider(
              value: _quality,
              min: 10,
              max: 95,
              divisions: 17,
              label: '${_quality.round()}%',
              onChanged: _isCompressing
                  ? null
                  : (value) => setState(() => _quality = value),
            ),
            const SizedBox(height: 8),
            Text(
              'Output Format',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final format in CompressionOutputFormat.values)
                  ChoiceChip(
                    label: Text(format.label),
                    selected: _outputFormat == format,
                    onSelected: _isCompressing
                        ? null
                        : (_) => setState(() => _outputFormat = format),
                  ),
              ],
            ),
            if (effectiveExtension == 'png') ...[
              const SizedBox(height: 10),
              Text(
                'Note: PNG is lossless, so quality adjustment has minimal impact on PNG size. Choose JPG or WebP for stronger compression.',
                style: textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
            ],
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
                    _progressMessage ?? 'Compressing image...',
                    style: textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: _cancelCompression,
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

  Widget _buildResultCard(BuildContext context, CompressionResult result) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final savingsText = formatCompressionDelta(
      result.originalBytes,
      result.compressedBytes,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Compression Result', style: textTheme.titleMedium),
            const SizedBox(height: 12),
            if (result.targetBytes != null) ...[
              StatusBanner(
                tone: result.targetMet
                    ? StatusBannerTone.success
                    : StatusBannerTone.warning,
                title: result.targetMet
                    ? 'Target size reached (${formatBytes(result.targetBytes!)})'
                    : 'Target size not reached',
                message: result.formatLimitationNote ??
                    'Compressed using ${result.usedQuality}% quality.',
              ),
              const SizedBox(height: 14),
            ] else if (result.formatLimitationNote != null) ...[
              StatusBanner(
                tone: StatusBannerTone.info,
                message: result.formatLimitationNote!,
              ),
              const SizedBox(height: 14),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 200),
                color: palette.surfaceElevated,
                child: Image.memory(
                  result.outputBytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(20),
                    child: Icon(Icons.image_outlined, size: 36),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ComparisonTile(
                    label: 'Before',
                    value: formatBytes(result.originalBytes),
                    subvalue: result.originalWidth != null &&
                            result.originalHeight != null
                        ? '${result.originalWidth} × ${result.originalHeight} px'
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ComparisonTile(
                    label: 'After (${result.outputExtension.toUpperCase()})',
                    value: formatBytes(result.compressedBytes),
                    subvalue: result.outputWidth != null &&
                            result.outputHeight != null
                        ? result.outputResolutionLabel
                        : null,
                    highlight: result.compressedBytes < result.originalBytes,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.analytics_outlined,
                    size: 18,
                    color: palette.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$savingsText • Quality ${result.usedQuality}%',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Output file: ${result.outputFileName}',
              style: textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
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
              onOpen: _openResult,
              onShare: _shareResult,
              onSaveCopy: _saveCopyResult,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 12,
          color: palette.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _ComparisonTile extends StatelessWidget {
  const _ComparisonTile({
    required this.label,
    required this.value,
    this.subvalue,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String? subvalue;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? palette.secondary.withValues(alpha: 0.5)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(
              color: highlight ? palette.secondary : palette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subvalue != null) ...[
            const SizedBox(height: 2),
            Text(
              subvalue!,
              style: textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
