import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import '../word_to_pdf/word_to_pdf_preferences.dart';

/// Settings screen providing theme selection, optional personal ConvertAPI
/// token configuration, privacy info, and app details.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    this.wordToPdfPreferences,
  });

  final ThemeController themeController;
  final WordToPdfPreferences? wordToPdfPreferences;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final WordToPdfPreferences _pdfPrefs;
  final TextEditingController _convertApiTokenController =
      TextEditingController();

  bool _obscureToken = true;
  bool _isSavingToken = false;
  String? _apiFeedbackMessage;
  StatusBannerTone _apiFeedbackTone = StatusBannerTone.info;

  @override
  void initState() {
    super.initState();
    _pdfPrefs = widget.wordToPdfPreferences ?? WordToPdfPreferences.instance;
    _initPreferences();
  }

  Future<void> _initPreferences() async {
    await _pdfPrefs.load();
    if (!mounted) return;
    _convertApiTokenController.text = _pdfPrefs.customConvertApiToken;
  }

  @override
  void dispose() {
    _convertApiTokenController.dispose();
    super.dispose();
  }

  Future<void> _saveConvertApiToken() async {
    final token = _convertApiTokenController.text.trim();
    if (token.isEmpty) {
      setState(() {
        _apiFeedbackTone = StatusBannerTone.warning;
        _apiFeedbackMessage =
            'API Token kosong. Tekan "Pakai Default" jika ingin kembali menggunakan API bawaan.';
      });
      return;
    }

    if (token.length < 8 || token.contains(RegExp(r'\s'))) {
      setState(() {
        _apiFeedbackTone = StatusBannerTone.error;
        _apiFeedbackMessage =
            'Format API Token tidak valid (minimal 8 karakter tanpa spasi).';
      });
      return;
    }

    setState(() => _isSavingToken = true);
    try {
      await _pdfPrefs.setCustomConvertApiToken(token);
      if (!mounted) return;
      setState(() {
        _isSavingToken = false;
        _apiFeedbackTone = StatusBannerTone.success;
        _apiFeedbackMessage =
            'API Token ConvertAPI pribadi tersimpan. Mode Ultra HD sekarang memakai akun Anda tanpa batas ${_pdfPrefs.dailyDefaultLimit}x/hari.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSavingToken = false;
        _apiFeedbackTone = StatusBannerTone.error;
        _apiFeedbackMessage = 'Gagal menyimpan API Token: $error';
      });
    }
  }

  Future<void> _resetConvertApiToken() async {
    setState(() => _isSavingToken = true);
    try {
      await _pdfPrefs.clearCustomConvertApiToken();
      _convertApiTokenController.clear();
      if (!mounted) return;
      setState(() {
        _isSavingToken = false;
        _apiFeedbackTone = StatusBannerTone.info;
        _apiFeedbackMessage =
            'Kembali ke API ConvertAPI default (batas ${_pdfPrefs.dailyDefaultLimit}x/hari).';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSavingToken = false;
        _apiFeedbackTone = StatusBannerTone.error;
        _apiFeedbackMessage = 'Gagal menghapus API Token: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.themeController, _pdfPrefs]),
          builder: (context, _) {
            final currentMode = widget.themeController.themeMode;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: ResponsiveCenter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Appearance',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Choose how PrivyTools looks. Changes apply immediately and are saved locally.',
                      style: textTheme.bodyMedium?.copyWith(fontSize: 13.5),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          _ThemeOptionTile(
                            title: 'Light Mode',
                            subtitle:
                                'Off-white canvas with crisp white cards and navy ink (default)',
                            icon: Icons.light_mode_rounded,
                            isSelected: currentMode == ThemeMode.light,
                            onTap: () => widget.themeController
                                .setThemeMode(ThemeMode.light),
                          ),
                          const Divider(),
                          _ThemeOptionTile(
                            title: 'Dark Mode',
                            subtitle:
                                'Deep navy interface with cobalt blue & teal accents',
                            icon: Icons.dark_mode_rounded,
                            isSelected: currentMode == ThemeMode.dark,
                            onTap: () => widget.themeController
                                .setThemeMode(ThemeMode.dark),
                          ),
                          const Divider(),
                          _ThemeOptionTile(
                            title: 'System Default',
                            subtitle: 'Follows your device display appearance',
                            icon: Icons.brightness_auto_rounded,
                            isSelected: currentMode == ThemeMode.system,
                            onTap: () => widget.themeController
                                .setThemeMode(ThemeMode.system),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),

                    Text(
                      'Word to PDF — API ConvertAPI (Opsional)',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Secara default sudah siap pakai (${_pdfPrefs.dailyDefaultLimit}x/hari untuk Ultra HD). Isi API Token pribadi Anda di bawah ini hanya jika ingin bebas batas harian.',
                      style: textTheme.bodyMedium?.copyWith(fontSize: 13.5),
                    ),
                    const SizedBox(height: 12),
                    _buildWordToPdfApiCard(context),
                    const SizedBox(height: 26),

                    Text(
                      'Privacy & Processing',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _PrivacyRow(
                              icon: Icons.shield_outlined,
                              iconColor: palette.secondary,
                              title: 'Local-First Processing',
                              description:
                                  'Tools marked LOCAL PROCESSING run directly on your device without sending files online.',
                            ),
                            const SizedBox(height: 14),
                            _PrivacyRow(
                              icon: Icons.cloud_sync_outlined,
                              iconColor: palette.primary,
                              title: 'Transparent Cloud Consent',
                              description:
                                  'Any feature using an external service will clearly ask for your permission before uploading files.',
                            ),
                            const SizedBox(height: 14),
                            _PrivacyRow(
                              icon: Icons.person_off_outlined,
                              iconColor: palette.textSecondary,
                              title: 'No Account Required',
                              description:
                                  'PrivyTools works without sign-in and stores preferences locally on your device.',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),

                    Text(
                      'About Application',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Column(
                        children: const [
                          _InfoTile(
                            label: 'Application',
                            value: AppConstants.appName,
                          ),
                          Divider(),
                          _InfoTile(
                            label: 'Developer',
                            value: 'Satriya Febriyan',
                          ),
                          Divider(),
                          _InfoTile(
                            label: 'Version',
                            value: AppConstants.appVersion,
                          ),
                          Divider(),
                          _InfoTile(
                            label: 'Target Platform',
                            value:
                                kIsWeb ? 'Web (Browser)' : 'Android (Primary)',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildWordToPdfApiCard(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final hasCustomToken = _pdfPrefs.hasCustomConvertApiToken;
    final remaining = _pdfPrefs.defaultApiRemainingToday;
    final limit = _pdfPrefs.dailyDefaultLimit;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: hasCustomToken
                        ? palette.secondaryContainer
                        : palette.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    hasCustomToken
                        ? Icons.verified_user_outlined
                        : Icons.key_rounded,
                    size: 20,
                    color:
                        hasCustomToken ? palette.secondary : palette.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'API ConvertAPI (Mode Ultra HD 98–100%)',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasCustomToken
                            ? 'Aktif: API Pribadi Anda (${_pdfPrefs.maskedCustomToken}) • Tanpa batas harian aplikasi'
                            : 'Aktif: API Default PrivyTools • Sisa kuota hari ini: $remaining/$limit',
                        style: textTheme.bodySmall?.copyWith(
                          color: hasCustomToken
                              ? palette.secondary
                              : palette.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_apiFeedbackMessage != null) ...[
              const SizedBox(height: 12),
              StatusBanner(
                tone: _apiFeedbackTone,
                message: _apiFeedbackMessage!,
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _convertApiTokenController,
              obscureText: _obscureToken,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'API Token ConvertAPI Pribadi (Opsional)',
                hintText: 'Kosongkan untuk memakai API default',
                prefixIcon: const Icon(Icons.vpn_key_outlined),
                suffixIcon: IconButton(
                  tooltip: _obscureToken ? 'Tampilkan token' : 'Sembunyikan',
                  onPressed: () =>
                      setState(() => _obscureToken = !_obscureToken),
                  icon: Icon(
                    _obscureToken
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _isSavingToken ? null : _saveConvertApiToken,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(
                    _isSavingToken ? 'Menyimpan...' : 'Simpan API Token',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: (_isSavingToken || !hasCustomToken)
                      ? null
                      : _resetConvertApiToken,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Pakai Default'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Token pribadi disimpan secara lokal di perangkat Anda, tidak pernah dikirim ke server PrivyTools, dan hanya dipakai langsung ke ConvertAPI saat mode Ultra HD dipilih.',
              style: textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected
                    ? palette.primaryContainer
                    : palette.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                size: 20,
                color: isSelected ? palette.primary : palette.textSecondary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 12.5,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: isSelected ? palette.primary : palette.textSecondary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _PrivacyRow extends StatelessWidget {
  const _PrivacyRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: iconColor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: textTheme.bodyMedium?.copyWith(fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
