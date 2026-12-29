import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../models/tool_item.dart';
import '../../shared/widgets/processing_badge.dart';
import '../../shared/widgets/responsive_center.dart';
import '../../shared/widgets/status_banner.dart';
import 'shopping_service.dart';

/// Offline Pencatat Belanja screen with multi-list support, live Rupiah totals,
/// budget tracking, checklist reset, and WhatsApp share formatting.
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({
    super.key,
    this.shoppingService,
  });

  final ShoppingService? shoppingService;

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  late final ShoppingService _service;
  String? _activeListId;

  @override
  void initState() {
    super.initState();
    _service = widget.shoppingService ?? ShoppingService.instance;
    _initLoad();
  }

  Future<void> _initLoad() async {
    await _service.load();
    if (!mounted) return;
    if (_service.lists.isNotEmpty) {
      setState(() => _activeListId ??= _service.lists.first.id);
    }
  }

  ShoppingListModel? get _activeList {
    final lists = _service.lists;
    if (lists.isEmpty) return null;
    for (final l in lists) {
      if (l.id == _activeListId) return l;
    }
    return lists.first;
  }

  Future<void> _showCreateListDialog() async {
    final result = await showDialog<({String name, int? budget})>(
      context: context,
      builder: (_) => const _CreateShoppingListDialog(),
    );

    if (result != null) {
      final list = await _service.createList(
        name: result.name,
        budgetRupiah: result.budget,
      );
      if (mounted) setState(() => _activeListId = list.id);
    }
  }

  Future<void> _showEditBudgetDialog(ShoppingListModel list) async {
    final result = await showDialog<({int? budget})>(
      context: context,
      builder: (_) => _EditBudgetDialog(initialBudget: list.budgetRupiah),
    );
    if (result != null) {
      await _service.updateListBudget(list.id, result.budget);
    }
  }

  Future<void> _showAddItemSheet(ShoppingListModel list) async {
    final result = await showModalBottomSheet<
        ({
          String name,
          double quantity,
          String unit,
          int price,
          ShoppingCategory category,
        })>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddShoppingItemSheet(),
    );

    if (result != null && result.name.trim().isNotEmpty) {
      await _service.addItem(
        listId: list.id,
        name: result.name,
        quantity: result.quantity,
        unit: result.unit,
        unitPriceRupiah: result.price,
        category: result.category,
      );
    }
  }

  Future<void> _copyForWhatsApp(ShoppingListModel list) async {
    final text = ShoppingService.formatForWhatsApp(list);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Daftar belanja disalin — siap tempel ke WhatsApp!'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _shareList(ShoppingListModel list) async {
    final text = ShoppingService.formatForWhatsApp(list);
    await SharePlus.instance.share(
      ShareParams(text: text, subject: list.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final active = _activeList;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Catat Belanja'),
            actions: [
              if (active != null && active.items.isNotEmpty)
                IconButton(
                  tooltip: 'Bagikan daftar',
                  onPressed: () => _shareList(active),
                  icon: const Icon(Icons.share_outlined),
                ),
            ],
          ),
          floatingActionButton: active == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _showAddItemSheet(active),
                  icon: const Icon(Icons.add_shopping_cart_rounded),
                  label: const Text('Tambah Barang'),
                ),
          body: SafeArea(
            child: active == null
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 96),
                    child: ResponsiveCenter(
                      maxWidth: 760,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const ProcessingBadge(
                                mode: ProcessingMode.local,
                                label: 'TERSIMPAN LOKAL',
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Hitung total otomatis, budget & bagikan WA',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Multi-list selector chips
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final list in _service.lists) ...[
                                  ChoiceChip(
                                    label: Text(list.name),
                                    selected: list.id == active.id,
                                    onSelected: (_) => setState(
                                      () => _activeListId = list.id,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                ActionChip(
                                  avatar: const Icon(Icons.add_rounded, size: 17),
                                  label: const Text('Daftar Baru'),
                                  onPressed: _showCreateListDialog,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Budget & Total summary card
                          _buildSummaryCard(context, active),

                          if (active.isOverBudget) ...[
                            const SizedBox(height: 12),
                            StatusBanner(
                              tone: StatusBannerTone.error,
                              title: 'Melebihi Anggaran!',
                              message:
                                  'Total belanja melebihi budget sebesar ${formatRupiah(active.overBudgetAmount)}.',
                            ),
                          ],

                          const SizedBox(height: 14),

                          // Quick actions row
                          if (active.items.isNotEmpty) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _copyForWhatsApp(active),
                                  icon: const Icon(Icons.copy_rounded, size: 16),
                                  label: const Text('Salin ke WA'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _service.resetAllChecks(active.id),
                                  icon: const Icon(
                                    Icons.restart_alt_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Reset Centang'),
                                ),
                                if (_service.lists.length > 1)
                                  TextButton.icon(
                                    onPressed: () async {
                                      await _service.deleteList(active.id);
                                      if (mounted &&
                                          _service.lists.isNotEmpty) {
                                        setState(
                                          () => _activeListId =
                                              _service.lists.first.id,
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 16,
                                    ),
                                    label: const Text('Hapus Daftar'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                          ],

                          if (active.items.isEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.shopping_basket_outlined,
                                      size: 42,
                                      color: palette.textSecondary,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Daftar belanja masih kosong',
                                      style: textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Ketuk "Tambah Barang" untuk mencatat item beserta estimasi harga. Semua data otomatis tersimpan permanen.',
                                      textAlign: TextAlign.center,
                                      style: textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (int i = 0; i < active.items.length; i++) ...[
                                    _buildItemTile(
                                      context,
                                      active.id,
                                      active.items[i],
                                    ),
                                    if (i < active.items.length - 1)
                                      const Divider(),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildSummaryCard(BuildContext context, ShoppingListModel list) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final progress = list.totalCount == 0
        ? 0.0
        : (list.checkedCount / list.totalCount).clamp(0.0, 1.0);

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
                        'Total Estimasi Belanja',
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatRupiah(list.totalRupiah),
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: list.isOverBudget
                              ? Theme.of(context).colorScheme.error
                              : palette.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _showEditBudgetDialog(list),
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                  label: Text(
                    list.budgetRupiah != null
                        ? formatRupiah(list.budgetRupiah!)
                        : 'Set Budget',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniMoneyStat(
                    label: 'Sudah Dibeli',
                    value: formatRupiah(list.checkedRupiah),
                    color: palette.secondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniMoneyStat(
                    label: 'Belum Dibeli',
                    value: formatRupiah(list.remainingRupiah),
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: palette.surfaceElevated,
                valueColor: AlwaysStoppedAnimation<Color>(palette.secondary),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${list.checkedCount} dari ${list.totalCount} item sudah masuk keranjang',
              style: textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemTile(
    BuildContext context,
    String listId,
    ShoppingItem item,
  ) {
    final palette = context.palette;
    final qtyStr = item.quantity == item.quantity.roundToDouble()
        ? item.quantity.round().toString()
        : item.quantity.toStringAsFixed(1);

    return ListTile(
      leading: Checkbox(
        value: item.isChecked,
        onChanged: (_) => _service.toggleItem(listId, item.id),
      ),
      title: Text(
        item.name,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          decoration: item.isChecked ? TextDecoration.lineThrough : null,
          color: item.isChecked ? palette.textSecondary : palette.textPrimary,
        ),
      ),
      subtitle: Text(
        '$qtyStr ${item.unit} • ${item.category.label}${item.subtotalRupiah > 0 ? ' • ${formatRupiah(item.subtotalRupiah)}' : ''}',
        style: TextStyle(fontSize: 12, color: palette.textSecondary),
      ),
      trailing: IconButton(
        tooltip: 'Hapus barang',
        onPressed: () => _service.deleteItem(listId, item.id),
        icon: Icon(Icons.close_rounded, size: 18, color: palette.textSecondary),
      ),
      onTap: () => _service.toggleItem(listId, item.id),
    );
  }
}

class _MiniMoneyStat extends StatelessWidget {
  const _MiniMoneyStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: palette.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateShoppingListDialog extends StatefulWidget {
  const _CreateShoppingListDialog();

  @override
  State<_CreateShoppingListDialog> createState() =>
      _CreateShoppingListDialogState();
}

class _CreateShoppingListDialogState extends State<_CreateShoppingListDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _budgetCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Daftar Belanja Baru'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nama Daftar',
              hintText: 'Contoh: Belanja Bulanan Ibu',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _budgetCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Target Anggaran Rp (Opsional)',
              hintText: 'Contoh: 250000',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final rawBudget = _budgetCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
            Navigator.of(context).pop((
              name: _nameCtrl.text,
              budget: int.tryParse(rawBudget),
            ));
          },
          child: const Text('Buat'),
        ),
      ],
    );
  }
}

class _EditBudgetDialog extends StatefulWidget {
  const _EditBudgetDialog({this.initialBudget});
  final int? initialBudget;

  @override
  State<_EditBudgetDialog> createState() => _EditBudgetDialogState();
}

class _EditBudgetDialogState extends State<_EditBudgetDialog> {
  late final TextEditingController _budgetCtrl;

  @override
  void initState() {
    super.initState();
    _budgetCtrl = TextEditingController(
      text: widget.initialBudget?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _budgetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Atur Anggaran Belanja'),
      content: TextField(
        controller: _budgetCtrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Target Anggaran (Rp)',
          hintText: 'Kosongkan untuk tanpa batas',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final raw = _budgetCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
            Navigator.of(context).pop((budget: int.tryParse(raw)));
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _AddShoppingItemSheet extends StatefulWidget {
  const _AddShoppingItemSheet();

  @override
  State<_AddShoppingItemSheet> createState() => _AddShoppingItemSheetState();
}

class _AddShoppingItemSheetState extends State<_AddShoppingItemSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _qtyCtrl = TextEditingController(text: '1');
  final TextEditingController _priceCtrl = TextEditingController();
  String _selectedUnit = kShoppingUnits.first;
  ShoppingCategory _selectedCat = ShoppingCategory.sembako;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tambah Barang Belanja',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nama Barang',
                  hintText: 'Contoh: Beras 5 kg / Telur',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Jumlah',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedUnit,
                      decoration: const InputDecoration(
                        labelText: 'Satuan',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final u in kShoppingUnits)
                          DropdownMenuItem(value: u, child: Text(u)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedUnit = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga Satuan Rp (Opsional)',
                  hintText: 'Contoh: 15000',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final cat in ShoppingCategory.values)
                    ChoiceChip(
                      label: Text(cat.label),
                      selected: _selectedCat == cat,
                      onSelected: (_) => setState(() => _selectedCat = cat),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    if (_nameCtrl.text.trim().isEmpty) return;
                    final qty =
                        double.tryParse(_qtyCtrl.text.replaceAll(',', '.')) ?? 1;
                    final rawPrice =
                        _priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                    Navigator.of(context).pop((
                      name: _nameCtrl.text,
                      quantity: qty,
                      unit: _selectedUnit,
                      price: int.tryParse(rawPrice) ?? 0,
                      category: _selectedCat,
                    ));
                  },
                  icon: const Icon(Icons.add_shopping_cart_rounded),
                  label: const Text('Tambahkan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
