import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/responsive_center.dart';
import 'home_illustrations.dart';

class _HomeToolTileData {
  const _HomeToolTileData({
    required this.title,
    required this.subtitle,
    required this.route,
    required this.illustration,
    this.badgeText,
  });

  final String title;
  final String subtitle;
  final String route;
  final Widget illustration;
  final String? badgeText;
}

class _ProductivityTileData {
  const _ProductivityTileData({
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;
}

/// Home screen featuring PrivyTools header, welcome hero, 2x2 main tools grid,
/// and upcoming productivity tools preview.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';

  static final List<_HomeToolTileData> _mainTools = [
    _HomeToolTileData(
      title: 'Kompres Gambar',
      subtitle: 'Target < 2MB',
      route: ToolCatalog.imageCompressor.route,
      illustration: const CompressToolIcon(),
      badgeText: '< 2MB',
    ),
    _HomeToolTileData(
      title: 'Gambar ke PDF',
      subtitle: 'Konversi & Gabung',
      route: ToolCatalog.imageToPdf.route,
      illustration: const ImageToPdfToolIcon(),
    ),
    _HomeToolTileData(
      title: 'Ubah Background',
      subtitle: 'Hapus & Ganti Latar',
      route: ToolCatalog.backgroundRemover.route,
      illustration: const BackgroundToolIcon(),
    ),
    _HomeToolTileData(
      title: 'Word ke PDF',
      subtitle: 'Konversi Dokumen',
      route: ToolCatalog.wordToPdf.route,
      illustration: const WordToPdfToolIcon(),
    ),
  ];

  static const List<_ProductivityTileData> _productivityTools = [
    _ProductivityTileData(
      title: 'Note / Catatan',
      icon: Icons.article_outlined,
    ),
    _ProductivityTileData(
      title: 'Catat Belanja',
      icon: Icons.fact_check_outlined,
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

  void _showQuickStartSheet() {
    final palette = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pilih Alat Utama',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                for (final tool in _mainTools)
                  ListTile(
                    leading: SizedBox(
                      width: 48,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: tool.illustration,
                      ),
                    ),
                    title: Text(
                      tool.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(tool.subtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push(tool.route);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showComingSoonNotice(String title) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$title akan tersedia pada pembaruan fitur berikutnya.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final query = _searchQuery.trim().toLowerCase();

    final visibleMainTools = query.isEmpty
        ? _mainTools
        : _mainTools
            .where(
              (t) =>
                  t.title.toLowerCase().contains(query) ||
                  t.subtitle.toLowerCase().contains(query),
            )
            .toList();

    final visibleProductivityTools = query.isEmpty
        ? _productivityTools
        : _productivityTools
            .where((t) => t.title.toLowerCase().contains(query))
            .toList();

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: ResponsiveCenter(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top brand header matching mockup
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: palette.primary,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.verified_user_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      AppConstants.appName,
                      style: textTheme.titleLarge?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              size: 12,
                              color: palette.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Offline & Secure',
                                overflow: TextOverflow.ellipsis,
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
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      onPressed: _toggleSearch,
                      tooltip: 'Cari alat',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        _isSearching
                            ? Icons.close_rounded
                            : Icons.search_rounded,
                        size: 22,
                        color: palette.textPrimary,
                      ),
                    ),
                    IconButton(
                      onPressed: () => context.go('/settings'),
                      tooltip: 'Pengaturan',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.settings_outlined,
                        size: 22,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),

                if (_isSearching) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Cari alat gambar atau dokumen...',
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

                const SizedBox(height: 14),

                // Hero welcome card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        palette.heroGradientStart,
                        palette.heroGradientEnd,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: palette.border),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: const Color(0xFF1E3A8A)
                                  .withValues(alpha: 0.06),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppConstants.heroTitle,
                              style: textTheme.titleLarge?.copyWith(
                                fontSize: 19.5,
                                fontWeight: FontWeight.w800,
                                height: 1.22,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              AppConstants.heroDescription,
                              style: textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.bolt_rounded,
                                  size: 16,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Proses Lokal • 100% Aman',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _showQuickStartSheet,
                              style: FilledButton.styleFrom(
                                backgroundColor: palette.primary,
                                foregroundColor: palette.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Mulai Sekarang'),
                                    SizedBox(width: 6),
                                    Icon(Icons.arrow_forward_rounded, size: 16),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const HeroClampIllustration(width: 76, height: 86),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // 4 Alat Utama section
                if (visibleMainTools.isNotEmpty) ...[
                  Text(
                    '4 Alat Utama',
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _MainToolsGrid(
                    tools: visibleMainTools,
                    onTapTool: (route) => context.push(route),
                  ),
                ],

                if (visibleMainTools.isEmpty &&
                    visibleProductivityTools.isEmpty) ...[
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'Tidak ada alat yang cocok dengan pencarian "$_searchQuery".',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],

                if (visibleProductivityTools.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Text(
                    'Alat Produktivitas (Segera Hadir)',
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ProductivityGrid(
                    items: visibleProductivityTools,
                    onTapItem: _showComingSoonNotice,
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

class _MainToolsGrid extends StatelessWidget {
  const _MainToolsGrid({
    required this.tools,
    required this.onTapTool,
  });

  final List<_HomeToolTileData> tools;
  final ValueChanged<String> onTapTool;

  @override
  Widget build(BuildContext context) {
    final rows = <List<_HomeToolTileData>>[];
    for (int i = 0; i < tools.length; i += 2) {
      rows.add(
        tools.sublist(i, (i + 2 <= tools.length) ? i + 2 : tools.length),
      );
    }

    return Column(
      children: [
        for (int r = 0; r < rows.length; r++) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _MainToolCard(
                    data: rows[r][0],
                    onTap: () => onTapTool(rows[r][0].route),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: rows[r].length > 1
                      ? _MainToolCard(
                          data: rows[r][1],
                          onTap: () => onTapTool(rows[r][1].route),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          if (r < rows.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _MainToolCard extends StatelessWidget {
  const _MainToolCard({
    required this.data,
    required this.onTap,
  });

  final _HomeToolTileData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: data.illustration,
                      ),
                    ),
                    if (data.badgeText != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: palette.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          data.badgeText!,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: palette.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  data.title,
                  style: textTheme.titleSmall?.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  data.subtitle,
                  style: textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: palette.textSecondary,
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

class _ProductivityGrid extends StatelessWidget {
  const _ProductivityGrid({
    required this.items,
    required this.onTapItem,
  });

  final List<_ProductivityTileData> items;
  final ValueChanged<String> onTapItem;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < items.length; i++) ...[
            Expanded(
              child: _ProductivityCard(
                data: items[i],
                onTap: () => onTapItem(items[i].title),
              ),
            ),
            if (i < items.length - 1) const SizedBox(width: 12),
          ],
          if (items.length == 1) ...[
            const SizedBox(width: 12),
            const Expanded(child: SizedBox.shrink()),
          ],
        ],
      ),
    );
  }
}

class _ProductivityCard extends StatelessWidget {
  const _ProductivityCard({
    required this.data,
    required this.onTap,
  });

  final _ProductivityTileData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: palette.surfaceElevated.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(
                  data.icon,
                  size: 24,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        data.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.border),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '+ Segera Hadir',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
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
