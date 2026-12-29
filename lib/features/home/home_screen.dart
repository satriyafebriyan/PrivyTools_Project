import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/responsive_center.dart';

class _FeaturedToolData {
  const _FeaturedToolData({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.route,
    required this.icon,
    required this.gradientStart,
    required this.gradientEnd,
  });

  final String title;
  final String subtitle;
  final String badge;
  final String route;
  final IconData icon;
  final Color gradientStart;
  final Color gradientEnd;
}

class _SquircleToolData {
  const _SquircleToolData({
    required this.title,
    required this.keywords,
    required this.route,
    required this.icon,
    required this.lightBg,
    required this.darkBg,
    required this.iconColor,
  });

  final String title;
  final String keywords;
  final String route;
  final IconData icon;
  final Color lightBg;
  final Color darkBg;
  final Color iconColor;
}

class _ProductivityTileData {
  const _ProductivityTileData({
    required this.title,
    required this.badge,
    required this.route,
    required this.icon,
    required this.keywords,
  });

  final String title;
  final String badge;
  final String route;
  final IconData icon;
  final String keywords;
}

/// Home screen faithfully implementing the Opsi 3 Bento Dashboard mockup:
/// - Brand header with custom app icon, PrivyTools title & Offline/Secure pill
/// - Tall gradient Featured Bento cards (Scan Dokumen & Foto ke Teks OCR)
/// - Proportional square 3x2 pastel squircle utility grid
/// - Active productivity cards (Note / Catatan & Catat Belanja)
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';

  static final List<_FeaturedToolData> _featuredTools = [
    _FeaturedToolData(
      title: 'Scan Dokumen',
      subtitle: 'Scan KTP, KK & Ijazah ke PDF',
      badge: 'BARU',
      route: ToolCatalog.documentScanner.route,
      icon: Icons.document_scanner_outlined,
      gradientStart: const Color(0xFF2563EB),
      gradientEnd: const Color(0xFF1E40AF),
    ),
    _FeaturedToolData(
      title: 'Foto ke Teks (OCR)',
      subtitle: 'Ambil teks dari foto cepat',
      badge: 'AI OFFLINE',
      route: ToolCatalog.ocrText.route,
      icon: Icons.center_focus_strong_outlined,
      gradientStart: const Color(0xFF0D9488),
      gradientEnd: const Color(0xFF0F766E),
    ),
  ];

  static final List<_SquircleToolData> _utilityTools = [
    _SquircleToolData(
      title: 'Kompres Gambar',
      keywords: 'kompres kecilkan foto 2mb target',
      route: ToolCatalog.imageCompressor.route,
      icon: Icons.photo_size_select_small_rounded,
      lightBg: const Color(0xFFDBEAFE),
      darkBg: const Color(0xFF1D3461),
      iconColor: const Color(0xFF2563EB),
    ),
    _SquircleToolData(
      title: 'Gambar ke PDF',
      keywords: 'gambar foto pdf gabung merge',
      route: ToolCatalog.imageToPdf.route,
      icon: Icons.picture_as_pdf_outlined,
      lightBg: const Color(0xFFFEE2E2),
      darkBg: const Color(0xFF451A1A),
      iconColor: const Color(0xFFDC2626),
    ),
    _SquircleToolData(
      title: 'Ubah Background',
      keywords: 'background latar hapus pas foto merah biru',
      route: ToolCatalog.backgroundRemover.route,
      icon: Icons.person_search_outlined,
      lightBg: const Color(0xFFF3E8FF),
      darkBg: const Color(0xFF3B1D5E),
      iconColor: const Color(0xFF9333EA),
    ),
    _SquircleToolData(
      title: 'Word ke PDF',
      keywords: 'word docx dokumen konversi pdf',
      route: ToolCatalog.wordToPdf.route,
      icon: Icons.description_outlined,
      lightBg: const Color(0xFFE0E7FF),
      darkBg: const Color(0xFF232C5C),
      iconColor: const Color(0xFF4F46E5),
    ),
    _SquircleToolData(
      title: 'Ubah Ukuran',
      keywords: 'resize resizer ukuran pixel rasio pas foto 3x4 4x6',
      route: ToolCatalog.imageResizer.route,
      icon: Icons.open_in_full_rounded,
      lightBg: const Color(0xFFCCFBF1),
      darkBg: const Color(0xFF113B3D),
      iconColor: const Color(0xFF0D9488),
    ),
    _SquircleToolData(
      title: 'QR Tools',
      keywords: 'qr code barcode scan wifi generator url',
      route: ToolCatalog.qrTools.route,
      icon: Icons.qr_code_2_rounded,
      lightBg: const Color(0xFFFEF3C7),
      darkBg: const Color(0xFF4A3611),
      iconColor: const Color(0xFFD97706),
    ),
  ];

  static final List<_ProductivityTileData> _productivityTools = [
    _ProductivityTileData(
      title: 'Note / Catatan',
      badge: 'Privat',
      route: ToolCatalog.notes.route,
      icon: Icons.article_outlined,
      keywords: 'note catatan pin pdf checklist kuliah',
    ),
    _ProductivityTileData(
      title: 'Catat Belanja',
      badge: 'Budget',
      route: ToolCatalog.shopping.route,
      icon: Icons.fact_check_outlined,
      keywords: 'belanja budget harga checklist rupiah daftar',
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchQuery = '';
        _searchController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final query = _searchQuery.trim().toLowerCase();

    final visibleFeatured = query.isEmpty
        ? _featuredTools
        : _featuredTools
            .where(
              (t) =>
                  t.title.toLowerCase().contains(query) ||
                  t.subtitle.toLowerCase().contains(query) ||
                  t.badge.toLowerCase().contains(query),
            )
            .toList();

    final visibleUtilities = query.isEmpty
        ? _utilityTools
        : _utilityTools
            .where(
              (t) =>
                  t.title.toLowerCase().contains(query) ||
                  t.keywords.toLowerCase().contains(query),
            )
            .toList();

    final visibleProductivity = query.isEmpty
        ? _productivityTools
        : _productivityTools
            .where(
              (t) =>
                  t.title.toLowerCase().contains(query) ||
                  t.keywords.toLowerCase().contains(query),
            )
            .toList();

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          child: ResponsiveCenter(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top brand header matching Opsi 3
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/icons/app_icon.png',
                        width: 42,
                        height: 42,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [palette.primary, palette.secondary],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.verified_user_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppConstants.appName,
                            style: textTheme.titleLarge?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceElevated,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Offline & Secure',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _toggleSearch,
                      tooltip: 'Cari alat',
                      icon: Icon(
                        _isSearching
                            ? Icons.close_rounded
                            : Icons.search_rounded,
                        size: 25,
                        color: palette.textPrimary,
                      ),
                    ),
                    IconButton(
                      onPressed: () => context.go('/settings'),
                      tooltip: 'Pengaturan',
                      icon: Icon(
                        Icons.settings_outlined,
                        size: 25,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),

                if (_isSearching) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Cari alat: scan, OCR, note, belanja, QR...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: palette.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: palette.border),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // Main greeting title matching Opsi 3
                Text(
                  'Pilih alat yang Anda butuhkan',
                  style: textTheme.headlineSmall?.copyWith(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: palette.textPrimary,
                  ),
                ),

                const SizedBox(height: 16),

                // 2 Tall Featured Bento Cards
                if (visibleFeatured.isNotEmpty) ...[
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < visibleFeatured.length; i++) ...[
                          Expanded(
                            child: _FeaturedBentoCard(
                              data: visibleFeatured[i],
                              onTap: () =>
                                  context.push(visibleFeatured[i].route),
                            ),
                          ),
                          if (i < visibleFeatured.length - 1)
                            const SizedBox(width: 12),
                        ],
                        if (visibleFeatured.length == 1) ...[
                          const SizedBox(width: 12),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // 3x2 Square Pastel Squircle Grid
                if (visibleUtilities.isNotEmpty) ...[
                  Text(
                    'Semua Alat Utilitas',
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _UtilitySquircleGrid(
                    tools: visibleUtilities,
                    isDark: isDark,
                    onTapTool: (route) => context.push(route),
                  ),
                ],

                if (visibleFeatured.isEmpty &&
                    visibleUtilities.isEmpty &&
                    visibleProductivity.isEmpty) ...[
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        'Tidak ada alat yang cocok dengan pencarian "$_searchQuery".',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],

                // Active Productivity Cards (Note & Catat Belanja)
                if (visibleProductivity.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Alat Produktivitas',
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < visibleProductivity.length; i++) ...[
                          Expanded(
                            child: _ProductivityCard(
                              data: visibleProductivity[i],
                              isDark: isDark,
                              onTap: () =>
                                  context.push(visibleProductivity[i].route),
                            ),
                          ),
                          if (i < visibleProductivity.length - 1)
                            const SizedBox(width: 10),
                        ],
                        if (visibleProductivity.length == 1) ...[
                          const SizedBox(width: 10),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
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

class _FeaturedBentoCard extends StatelessWidget {
  const _FeaturedBentoCard({
    required this.data,
    required this.onTap,
  });

  final _FeaturedToolData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 148),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [data.gradientStart, data.gradientEnd],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: data.gradientStart.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: Colors.white.withValues(alpha: 0.16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      data.icon,
                      color: Colors.white,
                      size: 36,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          data.badge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      data.subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.90),
                        fontSize: 11.5,
                        height: 1.32,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UtilitySquircleGrid extends StatelessWidget {
  const _UtilitySquircleGrid({
    required this.tools,
    required this.isDark,
    required this.onTapTool,
  });

  final List<_SquircleToolData> tools;
  final bool isDark;
  final ValueChanged<String> onTapTool;

  @override
  Widget build(BuildContext context) {
    final rows = <List<_SquircleToolData>>[];
    for (int i = 0; i < tools.length; i += 3) {
      rows.add(
        tools.sublist(i, (i + 3 <= tools.length) ? i + 3 : tools.length),
      );
    }

    return Column(
      children: [
        for (int r = 0; r < rows.length; r++) ...[
          Row(
            children: [
              for (int c = 0; c < 3; c++) ...[
                Expanded(
                  child: c < rows[r].length
                      ? AspectRatio(
                          aspectRatio: 0.96,
                          child: _UtilitySquircleCard(
                            data: rows[r][c],
                            isDark: isDark,
                            onTap: () => onTapTool(rows[r][c].route),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (c < 2) const SizedBox(width: 11),
              ],
            ],
          ),
          if (r < rows.length - 1) const SizedBox(height: 11),
        ],
      ],
    );
  }
}

class _UtilitySquircleCard extends StatelessWidget {
  const _UtilitySquircleCard({
    required this.data,
    required this.isDark,
    required this.onTap,
  });

  final _SquircleToolData data;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: palette.border.withValues(alpha: isDark ? 0.9 : 0.75),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.045),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: isDark ? data.darkBg : data.lightBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    data.icon,
                    color: data.iconColor,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      data.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductivityCard extends StatelessWidget {
  const _ProductivityCard({
    required this.data,
    required this.isDark,
    required this.onTap,
  });

  final _ProductivityTileData data;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: palette.border.withValues(alpha: isDark ? 0.9 : 0.8),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
            child: Row(
              children: [
                Icon(
                  data.icon,
                  size: 20,
                  color: palette.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    data.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    data.badge,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: palette.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
