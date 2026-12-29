import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/services/local_file_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_formatters.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/output_actions_bar.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import 'qr_tools_service.dart';

/// Offline QR Tools screen featuring:
/// - Tab 1: QR Generator (Text, URL, Wi-Fi) with PNG export & share
/// - Tab 2: Live Camera QR Scanner (Android/iOS) with Wi-Fi/URL parsing
class QrToolsScreen extends StatefulWidget {
  const QrToolsScreen({
    super.key,
    this.fileService,
    this.qrService,
  });

  final LocalFileService? fileService;
  final QrToolsService? qrService;

  @override
  State<QrToolsScreen> createState() => _QrToolsScreenState();
}

class _QrToolsScreenState extends State<QrToolsScreen> {
  static const List<({String label, Color color})> _fgColors = [
    (label: 'Navy', color: Color(0xFF0F172A)),
    (label: 'Biru', color: Color(0xFF2563EB)),
    (label: 'Teal', color: Color(0xFF0D9488)),
    (label: 'Ungu', color: Color(0xFF6D28D9)),
  ];

  late final LocalFileService _fileService;
  late final QrToolsService _qrService;

  final TextEditingController _textOrUrlController = TextEditingController();
  final TextEditingController _wifiSsidController = TextEditingController();
  final TextEditingController _wifiPasswordController = TextEditingController();

  int _activeTab = 0; // 0 = Buat QR, 1 = Scan QR
  QrContentType _contentType = QrContentType.text;
  QrWifiSecurity _wifiSecurity = QrWifiSecurity.wpa;
  Color _fgColor = _fgColors.first.color;

  SavedOutputFile? _savedQrFile;
  ParsedQrPayload? _scannedPayload;
  MobileScannerController? _scannerController;
  bool _scannerPaused = false;
  bool _torchOn = false;

  bool _isSaving = false;
  bool _isSharingOrOpening = false;
  String? _errorMessage;
  String? _infoMessage;

  bool get _supportsLiveCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? LocalFileService.platform();
    _qrService = widget.qrService ?? QrToolsService(fileService: _fileService);
  }

  @override
  void dispose() {
    _textOrUrlController.dispose();
    _wifiSsidController.dispose();
    _wifiPasswordController.dispose();
    _scannerController?.dispose();
    _fileService.clearTemporaryFiles();
    super.dispose();
  }

  String _currentQrPayload() {
    if (_contentType == QrContentType.wifi) {
      final ssid = _wifiSsidController.text.trim();
      if (ssid.isEmpty) return '';
      return QrToolsService.buildWifiPayload(
        ssid: ssid,
        password: _wifiPasswordController.text,
        security: _wifiSecurity,
      );
    }
    return _textOrUrlController.text.trim();
  }

  void _switchTab(int index) {
    if (_activeTab == index) return;
    setState(() {
      _activeTab = index;
      _errorMessage = null;
      _infoMessage = null;
    });
    if (index == 1 && _supportsLiveCamera && _scannerController == null) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  Future<void> _saveQrPng() async {
    final payload = _currentQrPayload();
    if (payload.isEmpty) {
      setState(() {
        _errorMessage = _contentType == QrContentType.wifi
            ? 'Masukkan Nama Wi-Fi (SSID) terlebih dahulu.'
            : 'Masukkan teks atau URL terlebih dahulu.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final stem = _contentType == QrContentType.wifi
          ? 'wifi_${_wifiSsidController.text.trim()}'
          : 'privytools_qr';
      final saved = await _qrService.saveQrPng(
        data: payload,
        stemName: stem,
        foreground: _fgColor,
      );
      if (!mounted) return;
      setState(() {
        _savedQrFile = saved;
        _isSaving = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'Gagal menyimpan gambar QR: $error';
      });
    }
  }

  Future<void> _copyText(String value, String label) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    setState(() {
      _infoMessage = '$label berhasil disalin ke clipboard.';
      _errorMessage = null;
    });
  }

  Future<void> _openSavedQr() async {
    final file = _savedQrFile;
    if (file == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    final outcome = await _fileService.openOutput(file);
    if (!mounted) return;
    setState(() => _isSharingOrOpening = false);
    if (outcome.status != FileOpenStatus.success) {
      setState(() => _errorMessage = outcome.message ?? 'Gagal membuka PNG.');
    }
  }

  Future<void> _shareSavedQr() async {
    final file = _savedQrFile;
    if (file == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      await _fileService.shareOutput(file);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = 'Gagal membagikan: $error');
    } finally {
      if (mounted) setState(() => _isSharingOrOpening = false);
    }
  }

  Future<void> _saveCopyQr() async {
    final file = _savedQrFile;
    if (file == null || _isSharingOrOpening) return;
    setState(() => _isSharingOrOpening = true);
    try {
      final ok = await _fileService.exportCopy(file);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _infoMessage = kIsWeb
              ? 'Download dimulai untuk ${file.fileName}.'
              : 'Salinan QR PNG berhasil disimpan.';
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
    const tool = ToolCatalog.qrTools;

    return Scaffold(
      appBar: AppBar(title: const Text('QR Tools')),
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
                        'Buat QR (Teks/URL/Wi-Fi) & Scan QR 100% offline',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Mode switcher: Buat QR | Scan QR
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment<int>(
                        value: 0,
                        icon: Icon(Icons.qr_code_2_rounded),
                        label: Text('Buat QR'),
                      ),
                      ButtonSegment<int>(
                        value: 1,
                        icon: Icon(Icons.qr_code_scanner_rounded),
                        label: Text('Scan QR'),
                      ),
                    ],
                    selected: {_activeTab},
                    onSelectionChanged: (set) => _switchTab(set.first),
                  ),
                ),
                const SizedBox(height: 16),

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

                if (_activeTab == 0)
                  _buildGeneratorTab(context)
                else
                  _buildScannerTab(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGeneratorTab(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final payload = _currentQrPayload();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Jenis Konten QR',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in QrContentType.values)
                      ChoiceChip(
                        label: Text(type.label),
                        selected: _contentType == type,
                        onSelected: (_) => setState(() {
                          _contentType = type;
                          _savedQrFile = null;
                          _errorMessage = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_contentType == QrContentType.wifi) ...[
                  TextField(
                    controller: _wifiSsidController,
                    onChanged: (_) => setState(() => _savedQrFile = null),
                    decoration: const InputDecoration(
                      labelText: 'Nama Wi-Fi (SSID)',
                      hintText: 'Contoh: WiFi_Rumah',
                      prefixIcon: Icon(Icons.wifi_rounded),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sec in QrWifiSecurity.values)
                        ChoiceChip(
                          label: Text(sec.label),
                          selected: _wifiSecurity == sec,
                          onSelected: (_) => setState(() {
                            _wifiSecurity = sec;
                            _savedQrFile = null;
                          }),
                        ),
                    ],
                  ),
                  if (_wifiSecurity != QrWifiSecurity.nopass) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _wifiPasswordController,
                      onChanged: (_) => setState(() => _savedQrFile = null),
                      decoration: const InputDecoration(
                        labelText: 'Password Wi-Fi',
                        prefixIcon: Icon(Icons.lock_outline_rounded),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ] else ...[
                  TextField(
                    controller: _textOrUrlController,
                    maxLines: _contentType == QrContentType.text ? 3 : 1,
                    keyboardType: _contentType == QrContentType.url
                        ? TextInputType.url
                        : TextInputType.multiline,
                    onChanged: (_) => setState(() => _savedQrFile = null),
                    decoration: InputDecoration(
                      labelText: _contentType == QrContentType.url
                          ? 'Alamat URL / Link'
                          : 'Teks untuk QR Code',
                      hintText: _contentType == QrContentType.url
                          ? 'https://contoh.com'
                          : 'Ketik catatan, nomor, atau info...',
                      prefixIcon: Icon(
                        _contentType == QrContentType.url
                            ? Icons.link_rounded
                            : Icons.notes_rounded,
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Warna QR',
                  style: textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in _fgColors)
                      ChoiceChip(
                        avatar: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: item.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        label: Text(item.label),
                        selected: _fgColor == item.color,
                        onSelected: (_) => setState(() {
                          _fgColor = item.color;
                          _savedQrFile = null;
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Live QR Preview Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                if (payload.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      'Isi teks, URL, atau Wi-Fi di atas untuk melihat preview QR Code.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: palette.border),
                    ),
                    child: QrImageView(
                      data: payload,
                      version: QrVersions.auto,
                      size: 210,
                      backgroundColor: Colors.white,
                      eyeStyle: QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: _fgColor,
                      ),
                      dataModuleStyle: QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: _fgColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isSaving ? null : _saveQrPng,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_alt_rounded),
                      label: Text(
                        _isSaving ? 'Menyimpan...' : 'Simpan QR sebagai PNG',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (_savedQrFile != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusBanner(
                    tone: StatusBannerTone.success,
                    title: 'QR PNG Tersimpan',
                    message:
                        '${_savedQrFile!.fileName} (${formatBytes(_savedQrFile!.sizeBytes)})',
                  ),
                  const SizedBox(height: 12),
                  OutputActionsBar(
                    onOpen: _openSavedQr,
                    onShare: _shareSavedQr,
                    onSaveCopy: _saveCopyQr,
                    isBusy: _isSharingOrOpening,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildScannerTab(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_supportsLiveCamera)
          const StatusBanner(
            tone: StatusBannerTone.info,
            title: 'Scanner Kamera Khusus Android',
            message:
                'Pemindaian kamera langsung berjalan di perangkat Android/iOS. Anda tetap dapat membuat QR Code pada tab "Buat QR".',
          )
        else ...[
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SizedBox(
                  height: 290,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _scannerController,
                        onDetect: (capture) {
                          if (_scannerPaused) return;
                          for (final barcode in capture.barcodes) {
                            final raw = barcode.rawValue;
                            if (raw != null && raw.trim().isNotEmpty) {
                              setState(() {
                                _scannedPayload =
                                    QrToolsService.parsePayload(raw);
                                _scannerPaused = true;
                                _errorMessage = null;
                              });
                              break;
                            }
                          }
                        },
                      ),
                      Center(
                        child: Container(
                          width: 190,
                          height: 190,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.9),
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _scannerController?.toggleTorch();
                          if (mounted) setState(() => _torchOn = !_torchOn);
                        },
                        icon: Icon(
                          _torchOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                          size: 18,
                        ),
                        label: Text(_torchOn ? 'Flash Aktif' : 'Flash'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _scannerController?.switchCamera(),
                        icon: const Icon(Icons.cameraswitch_rounded, size: 18),
                        label: const Text('Ganti Kamera'),
                      ),
                      if (_scannerPaused)
                        FilledButton.icon(
                          onPressed: () => setState(() {
                            _scannerPaused = false;
                            _scannedPayload = null;
                          }),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Scan Lagi'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],

        if (_scannedPayload != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusBanner(
                    tone: StatusBannerTone.success,
                    title: 'QR Terdeteksi (${_scannedPayload!.typeLabel})',
                    message: _scannedPayload!.isWifi
                        ? 'SSID: ${_scannedPayload!.wifiSsid} • Keamanan: ${_scannedPayload!.wifiSecurity}'
                        : _scannedPayload!.raw,
                  ),
                  if (_scannedPayload!.isWifi &&
                      (_scannedPayload!.wifiPassword?.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Password Wi-Fi: ${_scannedPayload!.wifiPassword}',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _copyText(
                          _scannedPayload!.isWifi &&
                                  (_scannedPayload!.wifiPassword?.isNotEmpty ??
                                      false)
                              ? _scannedPayload!.wifiPassword!
                              : _scannedPayload!.raw,
                          _scannedPayload!.isWifi ? 'Password Wi-Fi' : 'Isi QR',
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: Text(
                          _scannedPayload!.isWifi
                              ? 'Salin Password'
                              : 'Salin Hasil',
                        ),
                      ),
                      if (_scannedPayload!.isWifi)
                        OutlinedButton.icon(
                          onPressed: () => _copyText(
                            _scannedPayload!.wifiSsid ?? '',
                            'Nama Wi-Fi',
                          ),
                          icon: const Icon(Icons.wifi_rounded, size: 18),
                          label: const Text('Salin Nama Wi-Fi'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
