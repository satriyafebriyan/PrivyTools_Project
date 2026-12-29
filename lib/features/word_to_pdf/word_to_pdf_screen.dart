import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/local_file_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_formatters.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/output_actions_bar.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import 'word_to_pdf_preferences.dart';
import 'word_to_pdf_service.dart';

/// Word to PDF screen supporting:
/// - Standar HD (Gotenberg, Online, 90-95%, unlimited)
/// - Ultra HD (ConvertAPI, Online, 98-100%, 3x/day on default API or unlimited with user's personal API token)
/// - Lokal (Offline, unlimited fallback for simple documents)
class WordToPdfScreen extends StatefulWidget {
  const WordToPdfScreen({
    super.key,
    this.fileService,
    this.wordToPdfService,
    this.preferences,
  });

  final LocalFileService? fileService;
  final WordToPdfService? wordToPdfService;
  final WordToPdfPreferences? preferences;

  @override
  State<WordToPdfScreen> createState() => _WordToPdfScreenState();
}

class _WordToPdfScreenState extends State<WordToPdfScreen> {
  late final LocalFileService _fileService;
  late final WordToPdfPreferences _preferences;
  late final WordToPdfService _wordToPdfService;

  final TextEditingController _fileNameController = TextEditingController();

  PickedDocxData? _selectedDocx;
  DocxInspectionSummary? _inspection;
  WordToPdfResult? _result;

  late WordToPdfEngine _engine;
  WordPdfPagePreset _pagePreset = WordPdfPagePreset.a4;

  bool _isPicking = false;
  bool _isConverting = false;
  bool _isSharingOrOpening = false;
  String? _progressStage;
  double? _progressValue;
  String? _errorMessage;
  String? _infoMessage;

  WordToPdfCancellationToken? _cancellationToken;

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? LocalFileService.platform();
    _preferences = widget.preferences ?? WordToPdfPreferences.instance;
    _wordToPdfService = widget.wordToPdfService ??
        WordToPdfService(
          fileService: _fileService,
          preferences: _preferences,
        );

    if (kIsWeb) {
      _engine = WordToPdfEngine.local;
    } else if (_wordToPdfService.hasGotenbergConfigured) {
      _engine = WordToPdfEngine.gotenberg;
    } else {
      _engine = WordToPdfEngine.cloud;
    }

    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    await _preferences.load();
    if (!mounted) return;
    if (!kIsWeb &&
        _engine == WordToPdfEngine.cloud &&
        _wordToPdfService.hasGotenbergConfigured &&
        !_preferences.hasCustomConvertApiToken &&
        _preferences.isDefaultApiDailyLimitReached) {
      setState(() => _engine = WordToPdfEngine.gotenberg);
    }
  }

  @override
  void dispose() {
    _cancellationToken?.cancel();
    _fileNameController.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  Future<void> _pickDocx() async {
    if (_isPicking || _isConverting) return;
    setState(() {
      _isPicking = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final picked = await _fileService.pickSingleDocx();
      if (!mounted) return;
      if (picked == null) {
        setState(() => _isPicking = false);
        return;
      }

      final inspection = _wordToPdfService.inspectDocx(picked.bytes);
      setState(() {
        _selectedDocx = picked;
        _inspection = inspection;
        _result = null;
        _isPicking = false;
        _errorMessage = null;
        _infoMessage = null;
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
        _errorMessage = 'Could not load document: $error';
      });
    }
  }

  void _clearDocument() {
    if (_isConverting) return;
    setState(() {
      _selectedDocx = null;
      _inspection = null;
      _result = null;
      _errorMessage = null;
      _infoMessage = null;
    });
  }

  void _openSettings() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/settings');
    } else {
      setState(() {
        _infoMessage =
            'Buka tab Pengaturan untuk mengisi API Token ConvertAPI pribadi Anda.';
      });
    }
  }

  Future<bool> _askUploadConsent(WordToPdfEngine engine) async {
    final isGotenberg = engine == WordToPdfEngine.gotenberg;
    final hasPersonalKey = _preferences.hasCustomConvertApiToken;
    final remaining = _preferences.defaultApiRemainingToday;
    final limit = _preferences.dailyDefaultLimit;

    final title = isGotenberg
        ? 'Persetujuan Upload Gotenberg'
        : 'Persetujuan Upload ConvertAPI';

    final body = isGotenberg
        ? 'Dokumen DOCX Anda akan dikirim ke server Gotenberg (LibreOffice) secara online untuk dikonversi menjadi PDF (akurasi ~90–95%, tanpa batas harian).\n\n'
            'File tidak disimpan permanen setelah konversi selesai. Jika ingin 100% offline, pilih Mode Lokal. Lanjutkan konversi?'
        : (hasPersonalKey
            ? 'Dokumen DOCX Anda akan dikirim langsung ke ConvertAPI menggunakan API Token pribadi Anda (akurasi ~98–100%, tanpa batas harian aplikasi).\n\n'
                'Parameter StoreFile=false diaktifkan dan PrivyTools tidak menyimpan salinan dokumen. Lanjutkan konversi?'
            : 'Dokumen DOCX Anda akan dikirim ke ConvertAPI secara online untuk hasil presisi tinggi (~98–100% mirip Microsoft Word).\n\n'
                'Konversi ini menggunakan API default PrivyTools (sisa kuota hari ini: $remaining/$limit) dengan StoreFile=false. Lanjutkan konversi?');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Setuju & Konversi'),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _convertToPdf() async {
    final docx = _selectedDocx;
    if (docx == null || _isConverting) return;

    await _preferences.load();
    if (!mounted) return;

    if (_engine == WordToPdfEngine.cloud &&
        _preferences.isDefaultApiDailyLimitReached) {
      setState(() {
        _errorMessage =
            'Batas harian ConvertAPI default (${_preferences.dailyDefaultLimit}x/hari) telah tercapai. Gunakan Standar HD (Gotenberg), Mode Lokal, atau pasang API Token pribadi di Pengaturan.';
      });
      return;
    }

    bool consentGranted = false;
    if (_engine == WordToPdfEngine.cloud ||
        _engine == WordToPdfEngine.gotenberg) {
      consentGranted = await _askUploadConsent(_engine);
      if (!mounted || !consentGranted) return;
    }

    final token = WordToPdfCancellationToken();
    _cancellationToken = token;

    setState(() {
      _isConverting = true;
      _progressStage = switch (_engine) {
        WordToPdfEngine.gotenberg => 'Menyiapkan upload Gotenberg...',
        WordToPdfEngine.cloud => 'Menyiapkan upload ConvertAPI...',
        WordToPdfEngine.local => 'Starting local conversion...',
      };
      _progressValue = 0.08;
      _errorMessage = null;
      _infoMessage = null;
      _result = null;
    });

    try {
      final result = await _wordToPdfService.convertToPdf(
        docx: docx,
        engine: _engine,
        pagePreset: _pagePreset,
        customFileName: _fileNameController.text,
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
        _result = result;
        _isConverting = false;
        _progressStage = null;
        _progressValue = null;
      });
    } on WordToPdfCancelledException {
      if (!mounted) return;
      setState(() {
        _isConverting = false;
        _progressStage = null;
        _progressValue = null;
        _infoMessage = 'Conversion cancelled. No PDF file was saved.';
      });
    } on GotenbergException catch (error) {
      if (!mounted) return;
      setState(() {
        _isConverting = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = error.message;
      });
    } on ConvertApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isConverting = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = error.isDailyLimitReached
            ? error.message
            : (error.isAuthOrQuota
                ? '${error.message} Anda tetap dapat menggunakan Standar HD (Gotenberg) atau Mode Lokal (Offline).'
                : error.message);
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isConverting = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isConverting = false;
        _progressStage = null;
        _progressValue = null;
        _errorMessage = 'Failed to convert DOCX to PDF: $error';
      });
    }
  }

  void _cancelConversion() {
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
    const tool = ToolCatalog.wordToPdf;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Word to PDF'),
        actions: [
          IconButton(
            tooltip: 'Pengaturan API ConvertAPI',
            onPressed: _openSettings,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _preferences,
          builder: (context, _) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: ResponsiveCenter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tool summary & honest engine scope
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
                                    color: palette.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    tool.icon,
                                    color: palette.secondary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tool.title,
                                        style:
                                            textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ProcessingBadge(
                                        mode: _engine == WordToPdfEngine.local
                                            ? ProcessingMode.local
                                            : ProcessingMode.cloudOrLocal,
                                        label: switch (_engine) {
                                          WordToPdfEngine.gotenberg =>
                                            'ONLINE • GOTENBERG (90–95%)',
                                          WordToPdfEngine.cloud =>
                                            'ONLINE • CONVERTAPI (98–100%)',
                                          WordToPdfEngine.local =>
                                            'LOCAL PROCESSING (OFFLINE)',
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              switch (_engine) {
                                WordToPdfEngine.gotenberg =>
                                  'Dokumen tidak terlalu kompleks bisa memakai Gotenberg (akurasi 90–95% mirip Word, wajib online, bisa digunakan terus-menerus tanpa batas harian).',
                                WordToPdfEngine.cloud =>
                                  'Dokumen kompleks disarankan memakai ConvertAPI (akurasi 98–100% mirip Microsoft Word, wajib online). Default dibatasi ${_preferences.dailyDefaultLimit}x/hari atau tanpa batas jika memakai API Token pribadi di Pengaturan.',
                                WordToPdfEngine.local =>
                                  'Mengonversi dokumen .docx langsung di perangkat Anda 100% offline tanpa internet & tanpa batas kuota (mendukung tabel merge, warna, border, dan gambar di Android).',
                              },
                              style:
                                  textTheme.bodyMedium?.copyWith(fontSize: 13.5),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              switch (_engine) {
                                WordToPdfEngine.gotenberg =>
                                  'Cocok untuk laporan, surat, tugas kuliah dengan tabel & gambar standar. Tidak memakan kuota ConvertAPI.',
                                WordToPdfEngine.cloud =>
                                  'Mempertahankan tabel merge rumit, grafik, equation, margin, header/footer, dan font secara presisi.',
                                WordToPdfEngine.local =>
                                  'Cocok untuk dokumen teks, tabel, dan gambar secara offline. Untuk layout Word yang sangat rumit (equation/chart/multi-kolom kompleks), gunakan Ultra HD (ConvertAPI).',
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
                    const SizedBox(height: 16),

                    if (_errorMessage != null) ...[
                      StatusBanner(
                        tone: StatusBannerTone.error,
                        title: 'Conversion Notice',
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

                    if (_selectedDocx == null)
                      _buildEmptyPickerCard(context)
                    else ...[
                      _buildSelectedDocxCard(
                        context,
                        _selectedDocx!,
                        _inspection,
                      ),
                      const SizedBox(height: 16),
                      _buildEngineCard(context),
                      const SizedBox(height: 16),
                      _buildOptionsCard(context),
                      const SizedBox(height: 16),
                      _buildConvertAction(context),
                    ],

                    if (_isConverting) ...[
                      const SizedBox(height: 14),
                      _buildProgressCard(context),
                    ],

                    if (_result != null) ...[
                      const SizedBox(height: 18),
                      _buildResultCard(context, _result!),
                    ],
                  ],
                ),
              ),
            );
          },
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
                Icons.upload_file_rounded,
                size: 30,
                color: palette.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Select a DOCX document to convert',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Supports standard unencrypted .docx files. Legacy binary .doc files are not supported.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isPicking ? null : _pickDocx,
                icon: _isPicking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.folder_open_rounded),
                label: Text(
                  _isPicking ? 'Opening picker...' : 'Select DOCX File',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDocxCard(
    BuildContext context,
    PickedDocxData docx,
    DocxInspectionSummary? inspection,
  ) {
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
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.description_outlined,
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
                        docx.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${docx.formatLabel} • ${formatBytes(docx.sizeBytes)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (inspection != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetricChip(
                    icon: Icons.notes_rounded,
                    label: '${inspection.paragraphCount} paragraphs',
                  ),
                  if (inspection.tableCount > 0)
                    _MetricChip(
                      icon: Icons.table_chart_outlined,
                      label: '${inspection.tableCount} tables',
                    ),
                  if (inspection.imageCount > 0)
                    _MetricChip(
                      icon: Icons.image_outlined,
                      label: '${inspection.imageCount} media',
                    ),
                ],
              ),
              const SizedBox(height: 12),
              StatusBanner(
                tone: inspection.isComplexDocument
                    ? StatusBannerTone.warning
                    : StatusBannerTone.info,
                message: inspection.isComplexDocument
                    ? 'Dokumen terdeteksi kompleks (tabel/header/grafik). Disarankan pakai Ultra HD — ConvertAPI (98–100%, online) untuk hasil paling mirip Word.'
                    : (_wordToPdfService.hasGotenbergConfigured
                        ? 'Dokumen tergolong tidak kompleks. Gunakan Standar HD — Gotenberg (90–95%, tanpa batas) atau Mode Lokal (offline) agar kuota ConvertAPI tetap hemat.'
                        : 'Dokumen tergolong tidak kompleks. Gunakan Mode Lokal (Offline, Tanpa Batas) agar kuota ConvertAPI (${_preferences.dailyDefaultLimit}×/hari) tetap hemat.'),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: (_isPicking || _isConverting) ? null : _pickDocx,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Change File'),
                ),
                TextButton.icon(
                  onPressed: _isConverting ? null : _clearDocument,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEngineCard(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final hasPersonalKey = _preferences.hasCustomConvertApiToken;
    final remaining = _preferences.defaultApiRemainingToday;
    final limit = _preferences.dailyDefaultLimit;
    final isDailyLimitReached = _preferences.isDefaultApiDailyLimitReached;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pilih Metode Konversi',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _isConverting ? null : _openSettings,
                  icon: const Icon(Icons.vpn_key_outlined, size: 16),
                  label: Text(
                    hasPersonalKey ? 'API Pribadi' : 'Atur API',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_wordToPdfService.hasGotenbergConfigured) ...[
              _EngineOptionTile(
                title: 'Standar HD (Gotenberg)',
                badge: 'Online • Akurasi 90–95% • Tanpa Batas',
                subtitle:
                    'Cocok untuk dokumen tidak terlalu kompleks. Bisa dipakai terus-menerus tanpa batas harian.',
                icon: Icons.cloud_done_outlined,
                isSelected: _engine == WordToPdfEngine.gotenberg,
                enabled: !_isConverting,
                onTap: () => setState(() {
                  _engine = WordToPdfEngine.gotenberg;
                  _errorMessage = null;
                }),
              ),
              const SizedBox(height: 10),
            ],
            _EngineOptionTile(
              title: 'Ultra HD (ConvertAPI)',
              badge: hasPersonalKey
                  ? 'Online • Akurasi 98–100% • API Pribadi (Tanpa Batas)'
                  : 'Online • Akurasi 98–100% • Sisa $remaining/$limit hari ini',
              subtitle: hasPersonalKey
                  ? 'Menggunakan API ConvertAPI dari akun Anda sendiri. Cocok untuk dokumen kompleks.'
                  : 'Cocok untuk dokumen kompleks & layout presisi. Wajib online, dibatasi $limit×/hari pada API default.',
              icon: Icons.auto_awesome_outlined,
              isSelected: _engine == WordToPdfEngine.cloud,
              enabled: !_isConverting,
              isWarningBadge: !hasPersonalKey && isDailyLimitReached,
              onTap: () => setState(() {
                _engine = WordToPdfEngine.cloud;
                _errorMessage = null;
              }),
            ),
            const SizedBox(height: 10),
            _EngineOptionTile(
              title: 'Lokal (Offline)',
              badge: '100% Offline • Tanpa Batas',
              subtitle:
                  'Diproses langsung di HP tanpa internet & tanpa kuota. Mendukung tabel merge, warna, border, dan gambar.',
              icon: Icons.offline_bolt_outlined,
              isSelected: _engine == WordToPdfEngine.local,
              enabled: !_isConverting,
              onTap: () => setState(() {
                _engine = WordToPdfEngine.local;
                _errorMessage = null;
              }),
            ),
            if (_engine == WordToPdfEngine.cloud && isDailyLimitReached) ...[
              const SizedBox(height: 12),
              StatusBanner(
                tone: StatusBannerTone.warning,
                title: 'Kuota Harian API Default Habis (0/$limit)',
                message: _wordToPdfService.hasGotenbergConfigured
                    ? 'Kuota ConvertAPI default akan reset besok. Gunakan Standar HD (Gotenberg) / Mode Lokal yang tanpa batas, atau masukkan API Token ConvertAPI pribadi Anda di Pengaturan.'
                    : 'Kuota ConvertAPI default akan reset besok. Gunakan Mode Lokal (Offline, Tanpa Batas) atau masukkan API Token ConvertAPI pribadi Anda di Pengaturan.',
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_wordToPdfService.hasGotenbergConfigured)
                    OutlinedButton.icon(
                      onPressed: _isConverting
                          ? null
                          : () => setState(() {
                                _engine = WordToPdfEngine.gotenberg;
                                _errorMessage = null;
                              }),
                      icon: const Icon(Icons.cloud_done_outlined, size: 16),
                      label: const Text('Pakai Gotenberg'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: _isConverting
                          ? null
                          : () => setState(() {
                                _engine = WordToPdfEngine.local;
                                _errorMessage = null;
                              }),
                      icon: const Icon(Icons.offline_bolt_outlined, size: 16),
                      label: const Text('Pakai Mode Lokal'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _isConverting ? null : _openSettings,
                    icon: const Icon(Icons.vpn_key_outlined, size: 16),
                    label: const Text('Isi API Pribadi'),
                  ),
                ],
              ),
            ],
            if (kIsWeb && _engine != WordToPdfEngine.local) ...[
              const SizedBox(height: 10),
              Text(
                'Catatan Web: pemanggilan langsung dari browser dibatasi CORS. Gunakan Mode Lokal di Web atau jalankan aplikasi Android.',
                style: textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOptionsCard(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'PDF Options',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (_engine == WordToPdfEngine.local) ...[
              Text(
                'Page Size',
                style: textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in WordPdfPagePreset.values)
                    ChoiceChip(
                      label: Text(preset.label),
                      selected: _pagePreset == preset,
                      onSelected: _isConverting
                          ? null
                          : (selected) {
                              if (selected) {
                                setState(() => _pagePreset = preset);
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ] else ...[
              Text(
                'Ukuran halaman, orientasi, dan margin otomatis mengikuti pengaturan asli dokumen Word.',
                style: textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _fileNameController,
              enabled: !_isConverting,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Output file name (optional)',
                hintText: 'Defaults to document name',
                prefixIcon: Icon(Icons.edit_outlined),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConvertAction(BuildContext context) {
    final blockedByQuota = _engine == WordToPdfEngine.cloud &&
        _preferences.isDefaultApiDailyLimitReached;
    final blockedByGotenberg = _engine == WordToPdfEngine.gotenberg &&
        !_wordToPdfService.hasGotenbergConfigured;

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: (_isConverting || blockedByQuota || blockedByGotenberg)
            ? null
            : _convertToPdf,
        icon: _isConverting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.picture_as_pdf_rounded),
        label: Text(
          _isConverting
              ? 'Converting...'
              : (blockedByQuota
                  ? 'Kuota Harian ConvertAPI Habis (0/${_preferences.dailyDefaultLimit})'
                  : (blockedByGotenberg
                      ? 'Standar HD Sedang Disiapkan'
                      : 'Convert to PDF')),
        ),
      ),
    );
  }

  Widget _buildProgressCard(BuildContext context) {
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
                  child: Text(
                    _progressStage ?? 'Converting document...',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _cancelConversion,
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text('Cancel'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _progressValue),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, WordToPdfResult result) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    final pagePart = result.pageCount > 0
        ? '${result.pageCount} page${result.pageCount == 1 ? '' : 's'}'
        : 'PDF';
    final sizePart = formatBytes(result.sizeBytes);
    final engineMessage = switch (result.engineUsed) {
      WordToPdfEngine.gotenberg =>
        'Converted to $pagePart ($sizePart) via Gotenberg (Standar HD 90–95%).',
      WordToPdfEngine.cloud => result.usedPersonalApiKey
          ? 'Converted to $pagePart ($sizePart) via ConvertAPI (API Pribadi).'
          : 'Converted to $pagePart ($sizePart) via ConvertAPI (API Default • sisa ${_preferences.defaultApiRemainingToday}/${_preferences.dailyDefaultLimit} hari ini).',
      WordToPdfEngine.local =>
        'Converted to $pagePart ($sizePart) locally (Offline).',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBanner(
              tone: StatusBannerTone.success,
              title: 'PDF Ready',
              message: engineMessage,
            ),
            const SizedBox(height: 14),
            Text(
              result.fileName,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Location: ${result.outputFile.locationLabel}',
              style: textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (result.pageCount > 0)
                  _MetricChip(
                    icon: Icons.pages_outlined,
                    label: '${result.pageCount} pages',
                  ),
                _MetricChip(
                  icon: Icons.notes_rounded,
                  label: '${result.paragraphCount} paragraphs',
                ),
                if (result.tableCount > 0)
                  _MetricChip(
                    icon: Icons.table_chart_outlined,
                    label: '${result.tableCount} tables',
                  ),
                if (result.embeddedImageCount > 0)
                  _MetricChip(
                    icon: Icons.image_outlined,
                    label: '${result.embeddedImageCount} images',
                  ),
              ],
            ),
            if (result.warnings.isNotEmpty) ...[
              const SizedBox(height: 12),
              StatusBanner(
                tone: StatusBannerTone.warning,
                title: 'Conversion Notes',
                message: result.warnings.join(' '),
              ),
            ],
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
    );
  }
}

class _EngineOptionTile extends StatelessWidget {
  const _EngineOptionTile({
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.enabled,
    required this.onTap,
    this.isWarningBadge = false,
  });

  final String title;
  final String badge;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final bool enabled;
  final VoidCallback onTap;
  final bool isWarningBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? palette.primaryContainer.withValues(alpha: 0.45)
              : palette.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? palette.primary : palette.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isSelected
                    ? palette.primaryContainer
                    : palette.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 19,
                color: isSelected ? palette.primary : palette.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                        color: isSelected
                            ? palette.primary
                            : palette.textSecondary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    badge,
                    style: textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isWarningBadge
                          ? Theme.of(context).colorScheme.error
                          : (isSelected
                              ? palette.primary
                              : palette.secondary),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: palette.secondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
