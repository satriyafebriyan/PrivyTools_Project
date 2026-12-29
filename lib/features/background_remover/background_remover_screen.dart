import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/local_file_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_formatters.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/output_actions_bar.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import 'background_remover_service.dart';

/// Phase 4 Background Remover & Background Replacer screen.
class BackgroundRemoverScreen extends StatefulWidget {
  const BackgroundRemoverScreen({
    super.key,
    this.fileService,
    this.removerService,
  });

  final LocalFileService? fileService;
  final BackgroundRemoverService? removerService;

  @override
  State<BackgroundRemoverScreen> createState() =>
      _BackgroundRemoverScreenState();
}

class _BackgroundRemoverScreenState extends State<BackgroundRemoverScreen> {
  late final LocalFileService _fileService;
  late final BackgroundRemoverService _removerService;

  final TextEditingController _apiKeyController = TextEditingController();

  PickedImageData? _sourceImage;
  CutoutResult? _cutout;
  PickedImageData? _bgImage;
  BgComposeResult? _savedResult;

  BgRemovalEngine _engine = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? BgRemovalEngine.mlKit
      : BgRemovalEngine.local;
  double _localSensitivity = 48;
  bool _rememberApiKey = false;
  bool _obscureApiKey = true;

  BgReplacementMode _bgMode = BgReplacementMode.transparent;
  BgColorPreset _selectedPreset = kBgColorPresets[2]; // Biru
  double _colorShade = 0.5; // 0.0 = gelap, 0.5 = normal, 1.0 = terang

  bool _showBefore = false;
  bool _splitCompare = false;
  double _splitRatio = 0.5;

  bool _isPicking = false;
  bool _isProcessing = false;
  bool _isSaving = false;
  bool _isSharingOrOpening = false;
  String? _progressStage;
  double? _progressValue;
  String? _errorMessage;
  String? _infoMessage;

  BgRemovalCancellationToken? _cancellationToken;

  Color get _effectiveSolidColor =>
      applyColorShade(_selectedPreset.color, _colorShade);

  String get _shadeLabel {
    if (_selectedPreset.label == 'Putih' && _colorShade >= 0.45) return 'Putih';
    if (_selectedPreset.label == 'Hitam' && _colorShade <= 0.55) return 'Hitam';
    if (_colorShade < 0.36) return '${_selectedPreset.label} Gelap';
    if (_colorShade > 0.64) return '${_selectedPreset.label} Terang';
    return _selectedPreset.label;
  }

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? LocalFileService.platform();
    _removerService =
        widget.removerService ?? BackgroundRemoverService(fileService: _fileService);
    _loadSavedApiKey();
  }

  Future<void> _loadSavedApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(BackgroundRemoverService.apiKeyPrefKey);
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() {
          _apiKeyController.text = saved;
          _rememberApiKey = true;
        });
      }
    } catch (_) {
      // Ignore storage read failure on unsupported test bindings.
    }
  }

  Future<void> _persistApiKeyPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_rememberApiKey && _apiKeyController.text.trim().isNotEmpty) {
        await prefs.setString(
          BackgroundRemoverService.apiKeyPrefKey,
          _apiKeyController.text.trim(),
        );
      } else {
        await prefs.remove(BackgroundRemoverService.apiKeyPrefKey);
      }
    } catch (_) {
      // Best-effort local preference storage.
    }
  }

  @override
  void dispose() {
    _cancellationToken?.cancel();
    _apiKeyController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _pickSourceImage() async {
    if (_isPicking || _isProcessing) return;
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
        _sourceImage = picked;
        _cutout = null;
        _savedResult = null;
        _showBefore = false;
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
        _errorMessage = 'Gagal memilih gambar: $error';
      });
    }
  }

  Future<void> _pickBackgroundImage() async {
    if (_isPicking || _isProcessing || _isSaving) return;
    setState(() {
      _isPicking = true;
      _errorMessage = null;
    });

    try {
      final picked = await _fileService.pickSingleImage();
      if (!mounted) return;
      if (picked == null) {
        setState(() => _isPicking = false);
        return;
      }
      setState(() {
        _bgImage = picked;
        _bgMode = BgReplacementMode.image;
        _savedResult = null;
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
        _errorMessage = 'Gagal memilih gambar background: $error';
      });
    }
  }

  Future<bool> _askCloudConsent() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Persetujuan Upload Slazzer API'),
          content: const Text(
            'Gambar Anda akan diunggah ke server pihak ketiga (api.slazzer.com) melalui internet untuk penghapusan background.\n\n'
            'Pemrosesan dan retensi gambar di server mengikuti kebijakan penyedia Slazzer. Setelah hasil transparan diterima, warna dan gambar latar dapat diubah secara lokal tanpa memotong kuota tambahan. Lanjutkan upload?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Setuju & Upload'),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _runRemoval() async {
    final source = _sourceImage;
    if (source == null || _isProcessing) return;

    bool consentGranted = false;
    if (_engine == BgRemovalEngine.cloud) {
      if (_apiKeyController.text.trim().isEmpty) {
        setState(() {
          _errorMessage =
              'Masukkan API key Slazzer Anda terlebih dahulu, atau gunakan Mode ML Kit / Lokal (gratis & offline).';
        });
        return;
      }
      consentGranted = await _askCloudConsent();
      if (!mounted || !consentGranted) return;
      await _persistApiKeyPreference();
    }

    final token = BgRemovalCancellationToken();
    _cancellationToken = token;

    setState(() {
      _isProcessing = true;
      _progressStage = _engine == BgRemovalEngine.cloud
          ? 'Menghubungkan ke Cloud AI...'
          : 'Memulai pemrosesan lokal...';
      _progressValue = 0.1;
      _errorMessage = null;
      _infoMessage = null;
      _savedResult = null;
    });

    try {
      final result = await _removerService.removeBackground(
        source: source,
        engine: _engine,
        localSensitivity: _localSensitivity,
        cloudApiKey: _apiKeyController.text,
        cloudConsentGranted: consentGranted,
        cancellationToken: token,
        onProgress: (stage, progress) {
          if (!mounted) return;
          setState(() {
            _progressStage = stage;
            _progressValue = progress;
          });
        },
      );

      if (!mounted) return;
      setState(() {
        _cutout = result;
        _isProcessing = false;
        _progressStage = null;
        _progressValue = null;
        _showBefore = false;
      });
    } on BgRemovalCancelledException {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _progressStage = null;
        _progressValue = null;
        _infoMessage = 'Penghapusan background dibatalkan.';
      });
    } on MlKitUnavailableException catch (error) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = error.message;
      });
    } on CloudBgRemovalException catch (error) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = error.message;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = 'Gagal menghapus background: $error';
      });
    }
  }

  Future<void> _saveFinalImage() async {
    final cutout = _cutout;
    if (cutout == null || _isSaving) return;

    if (_bgMode == BgReplacementMode.image && _bgImage == null) {
      setState(() {
        _errorMessage = 'Pilih gambar latar belakang terlebih dahulu.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final saved = await _removerService.composeAndSave(
        cutout: cutout,
        mode: _bgMode,
        solidColor: _bgMode == BgReplacementMode.solidColor
            ? _effectiveSolidColor
            : null,
        backgroundImage: _bgMode == BgReplacementMode.image ? _bgImage : null,
      );
      if (!mounted) return;
      setState(() {
        _savedResult = saved;
        _isSaving = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'Gagal menyimpan hasil: $error';
      });
    }
  }

  Future<void> _openOutput() async {
    final res = _savedResult;
    if (res == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    final outcome = await _fileService.openOutput(res.outputFile);
    if (!mounted) return;
    setState(() => _isSharingOrOpening = false);
    if (outcome.status != FileOpenStatus.success) {
      setState(() {
        _errorMessage = outcome.message ?? 'Tidak dapat membuka gambar hasil.';
      });
    }
  }

  Future<void> _shareOutput() async {
    final res = _savedResult;
    if (res == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      await _fileService.shareOutput(res.outputFile);
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal membagikan gambar: $error');
      }
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  Future<void> _saveCopyOutput() async {
    final res = _savedResult;
    if (res == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      final ok = await _fileService.exportCopy(res.outputFile);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download dimulai untuk ${res.fileName}.'
              : 'Salinan gambar berhasil disimpan.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal menyimpan salinan: $error');
      }
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    const tool = ToolCatalog.backgroundRemover;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Background Remover'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: ResponsiveCenter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Overview card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: palette.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                tool.icon,
                                color: palette.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Hapus & Ubah Background',
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ProcessingBadge(
                                    mode: _engine == BgRemovalEngine.cloud
                                        ? ProcessingMode.cloudOrLocal
                                        : ProcessingMode.local,
                                    label: _engine == BgRemovalEngine.cloud
                                        ? 'CLOUD AI (SLAZZER)'
                                        : 'LOCAL PROCESSING',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          switch (_engine) {
                            BgRemovalEngine.mlKit =>
                              'Google ML Kit Selfie Segmentation bekerja 100% offline & gratis tanpa kuota di Android untuk memisahkan subjek manusia/pas foto, lalu bebas ganti warna atau gambar background.',
                            BgRemovalEngine.local =>
                              'Mode Lokal Warna bekerja 100% offline tanpa kuota (cocok untuk latar polos/kontras atau di Web), lalu bebas ganti warna atau gambar background.',
                            BgRemovalEngine.cloud =>
                              'Mode Cloud memakai Slazzer API v2.0 (butuh internet, API key Slazzer Anda sendiri, dan persetujuan upload) untuk objek umum/produk.',
                          },
                          style: textTheme.bodySmall?.copyWith(
                            color: palette.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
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

                if (_sourceImage == null)
                  _buildEmptyPickerCard(context)
                else ...[
                  _buildEngineCard(context),
                  const SizedBox(height: 14),
                  _buildPreviewCard(context),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isProcessing ? null : _runRemoval,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high_rounded),
                      label: Text(
                        _isProcessing
                            ? 'Memproses...'
                            : (_cutout == null
                                ? 'Hapus Background'
                                : 'Proses Ulang Cutout'),
                      ),
                    ),
                  ),
                ],

                if (_isProcessing) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _progressStage ?? 'Memproses gambar...',
                                  style: textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _cancellationToken?.cancel(),
                                icon: const Icon(Icons.cancel_outlined, size: 18),
                                label: const Text('Batal'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: _progressValue),
                        ],
                      ),
                    ),
                  ),
                ],

                if (_cutout != null) ...[
                  const SizedBox(height: 16),
                  _buildBackgroundReplacerCard(context),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isSaving ? null : _saveFinalImage,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_alt_rounded),
                      label: Text(
                        _isSaving ? 'Menyimpan...' : 'Simpan Hasil PNG',
                      ),
                    ),
                  ),
                ],

                if (_savedResult != null) ...[
                  const SizedBox(height: 16),
                  _buildSavedResultCard(context, _savedResult!),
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
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: palette.primaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.add_photo_alternate_outlined,
                size: 30,
                color: palette.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Select an image to edit background',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Pilih foto JPG, PNG, atau WebP untuk menghapus atau mengganti background.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isPicking ? null : _pickSourceImage,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_isPicking ? 'Membuka...' : 'Pilih Gambar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEngineCard(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Metode Pemrosesan',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('ML Kit (Manusia • Offline)'),
                  selected: _engine == BgRemovalEngine.mlKit,
                  onSelected: _isProcessing
                      ? null
                      : (_) => setState(() => _engine = BgRemovalEngine.mlKit),
                ),
                ChoiceChip(
                  label: const Text('Lokal Warna (Polos • Offline)'),
                  selected: _engine == BgRemovalEngine.local,
                  onSelected: _isProcessing
                      ? null
                      : (_) => setState(() => _engine = BgRemovalEngine.local),
                ),
                ChoiceChip(
                  label: const Text('Cloud AI (Slazzer API)'),
                  selected: _engine == BgRemovalEngine.cloud,
                  onSelected: _isProcessing
                      ? null
                      : (_) => setState(() => _engine = BgRemovalEngine.cloud),
                ),
              ],
            ),
            if (_engine == BgRemovalEngine.mlKit) ...[
              const SizedBox(height: 10),
              Text(
                'Menggunakan Google ML Kit Selfie Segmentation langsung di perangkat Android (100% gratis, tanpa batas kuota & tanpa watermark).',
                style: textTheme.bodySmall,
              ),
            ] else if (_engine == BgRemovalEngine.local) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sensitivitas Deteksi Latar',
                      style: textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_localSensitivity.round()}',
                    style: textTheme.labelLarge,
                  ),
                ],
              ),
              Slider(
                value: _localSensitivity,
                min: 15,
                max: 110,
                divisions: 19,
                onChanged: _isProcessing
                    ? null
                    : (v) => setState(() => _localSensitivity = v),
              ),
            ] else ...[
              const SizedBox(height: 12),
              TextField(
                controller: _apiKeyController,
                enabled: !_isProcessing,
                obscureText: _obscureApiKey,
                decoration: InputDecoration(
                  labelText: 'Slazzer API Key Anda',
                  hintText: 'Masukkan API-KEY Slazzer pribadi Anda',
                  prefixIcon: const Icon(Icons.key_outlined),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscureApiKey = !_obscureApiKey),
                    icon: Icon(
                      _obscureApiKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                value: _rememberApiKey,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Simpan API key secara lokal di perangkat ini',
                  style: TextStyle(fontSize: 12.5),
                ),
                onChanged: _isProcessing
                    ? null
                    : (v) => setState(() => _rememberApiKey = v ?? false),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard(BuildContext context) {
    final source = _sourceImage!;
    final cutout = _cutout;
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
                        source.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${source.formatLabel} • ${formatBytes(source.sizeBytes)} • ${source.resolutionLabel}',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isProcessing ? null : _pickSourceImage,
                  tooltip: 'Ganti Gambar',
                  icon: const Icon(Icons.swap_horiz_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (cutout != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Sesudah'),
                    selected: !_showBefore && !_splitCompare,
                    onSelected: (_) => setState(() {
                      _showBefore = false;
                      _splitCompare = false;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Sebelum'),
                    selected: _showBefore && !_splitCompare,
                    onSelected: (_) => setState(() {
                      _showBefore = true;
                      _splitCompare = false;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Bandingkan'),
                    selected: _splitCompare,
                    onSelected: (_) => setState(() => _splitCompare = true),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 230,
                width: double.infinity,
                child: _buildCanvasPreview(source, cutout),
              ),
            ),
            if (cutout != null && _splitCompare) ...[
              const SizedBox(height: 6),
              Slider(
                value: _splitRatio,
                min: 0.05,
                max: 0.95,
                onChanged: (v) => setState(() => _splitRatio = v),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCanvasPreview(PickedImageData source, CutoutResult? cutout) {
    if (cutout == null || _showBefore) {
      return Container(
        color: Colors.black12,
        child: Image.memory(source.bytes, fit: BoxFit.contain),
      );
    }

    final aspectRatio =
        cutout.height > 0 ? cutout.width / cutout.height : 1.0;

    final afterCanvas = AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_bgMode == BgReplacementMode.transparent)
            const CustomPaint(painter: _PreviewCheckerPainter())
          else if (_bgMode == BgReplacementMode.solidColor)
            ColoredBox(color: _effectiveSolidColor)
          else if (_bgImage != null)
            Image.memory(_bgImage!.bytes, fit: BoxFit.cover)
          else
            const CustomPaint(painter: _PreviewCheckerPainter()),
          Image.memory(cutout.cutoutPngBytes, fit: BoxFit.fill),
        ],
      ),
    );

    if (!_splitCompare) {
      return Container(
        color: Colors.black12,
        alignment: Alignment.center,
        child: afterCanvas,
      );
    }

    return Container(
      color: Colors.black12,
      alignment: Alignment.center,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final dividerX = constraints.maxWidth * _splitRatio;
            return Stack(
              fit: StackFit.expand,
              children: [
                afterCanvas,
                ClipRect(
                  clipper: _LeftSplitClipper(widthFraction: _splitRatio),
                  child: Image.memory(source.bytes, fit: BoxFit.cover),
                ),
                Positioned(
                  left: dividerX - 1.5,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 3, color: Colors.white),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBackgroundReplacerCard(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ubah Background',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Transparan'),
                  selected: _bgMode == BgReplacementMode.transparent,
                  onSelected: (_) => setState(() {
                    _bgMode = BgReplacementMode.transparent;
                    _savedResult = null;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Warna Solid'),
                  selected: _bgMode == BgReplacementMode.solidColor,
                  onSelected: (_) => setState(() {
                    _bgMode = BgReplacementMode.solidColor;
                    _savedResult = null;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Gambar Latar'),
                  selected: _bgMode == BgReplacementMode.image,
                  onSelected: (_) => setState(() {
                    _bgMode = BgReplacementMode.image;
                    _savedResult = null;
                  }),
                ),
              ],
            ),

            if (_bgMode == BgReplacementMode.solidColor) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final preset in kBgColorPresets)
                    InkWell(
                      onTap: () => setState(() {
                        _selectedPreset = preset;
                        _savedResult = null;
                      }),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _selectedPreset == preset
                              ? palette.primaryContainer
                              : palette.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _selectedPreset == preset
                                ? palette.primary
                                : palette.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: preset.color,
                                shape: BoxShape.circle,
                                border: Border.all(color: palette.border),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              preset.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Nada Warna: $_shadeLabel',
                      style: textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _effectiveSolidColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.border),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Text('Gelap', style: TextStyle(fontSize: 11)),
                  Expanded(
                    child: Slider(
                      value: _colorShade,
                      min: 0.0,
                      max: 1.0,
                      divisions: 10,
                      onChanged: (v) => setState(() {
                        _colorShade = v;
                        _savedResult = null;
                      }),
                    ),
                  ),
                  const Text('Terang', style: TextStyle(fontSize: 11)),
                ],
              ),
            ],

            if (_bgMode == BgReplacementMode.image) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isPicking ? null : _pickBackgroundImage,
                      icon: const Icon(Icons.wallpaper_rounded, size: 18),
                      label: Text(
                        _bgImage == null
                            ? 'Pilih Gambar Background'
                            : 'Ganti Background',
                      ),
                    ),
                  ),
                  if (_bgImage != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => setState(() {
                        _bgImage = null;
                        _savedResult = null;
                      }),
                      tooltip: 'Hapus gambar background',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ],
              ),
              if (_bgImage != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Latar aktif: ${_bgImage!.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSavedResultCard(BuildContext context, BgComposeResult result) {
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
              title: 'Gambar Tersimpan',
              message:
                  '${result.width} × ${result.height} px • ${formatBytes(result.sizeBytes)}',
            ),
            const SizedBox(height: 12),
            Text(
              result.fileName,
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Lokasi: ${result.outputFile.locationLabel}',
              style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 14),
            OutputActionsBar(
              onOpen: _openOutput,
              onShare: _shareOutput,
              onSaveCopy: _saveCopyOutput,
              isBusy: _isSharingOrOpening,
            ),
          ],
        ),
      ),
    );
  }
}

class _LeftSplitClipper extends CustomClipper<Rect> {
  const _LeftSplitClipper({required this.widthFraction});
  final double widthFraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * widthFraction, size.height);

  @override
  bool shouldReclip(covariant _LeftSplitClipper oldClipper) =>
      oldClipper.widthFraction != widthFraction;
}

class _PreviewCheckerPainter extends CustomPainter {
  const _PreviewCheckerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 14.0;
    final light = Paint()..color = const Color(0xFFF8FAFC);
    final dark = Paint()..color = const Color(0xFFE2E8F0);
    final cols = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        canvas.drawRect(
          Rect.fromLTWH(c * cell, r * cell, cell, cell),
          (r + c).isEven ? light : dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
