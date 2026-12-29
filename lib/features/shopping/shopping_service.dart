import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ShoppingCategory { sembako, sayurBuah, minuman, rumahTangga, lainnya }

extension ShoppingCategoryX on ShoppingCategory {
  String get label {
    switch (this) {
      case ShoppingCategory.sembako:
        return 'Sembako';
      case ShoppingCategory.sayurBuah:
        return 'Sayur & Buah';
      case ShoppingCategory.minuman:
        return 'Minuman';
      case ShoppingCategory.rumahTangga:
        return 'Rumah Tangga';
      case ShoppingCategory.lainnya:
        return 'Lainnya';
    }
  }

  static ShoppingCategory fromName(String? raw) {
    return ShoppingCategory.values.firstWhere(
      (c) => c.name == raw,
      orElse: () => ShoppingCategory.lainnya,
    );
  }
}

const List<String> kShoppingUnits = [
  'pcs',
  'kg',
  'gram',
  'liter',
  'pak',
  'ikat',
  'bungkus',
  'botol',
];

@immutable
class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPriceRupiah,
    required this.category,
    this.isChecked = false,
  });

  final String id;
  final String name;
  final double quantity;
  final String unit;
  final int unitPriceRupiah;
  final ShoppingCategory category;
  final bool isChecked;

  int get subtotalRupiah => (quantity * unitPriceRupiah).round();

  ShoppingItem copyWith({
    String? name,
    double? quantity,
    String? unit,
    int? unitPriceRupiah,
    ShoppingCategory? category,
    bool? isChecked,
  }) {
    return ShoppingItem(
      id: id,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      unitPriceRupiah: unitPriceRupiah ?? this.unitPriceRupiah,
      category: category ?? this.category,
      isChecked: isChecked ?? this.isChecked,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'unitPriceRupiah': unitPriceRupiah,
        'category': category.name,
        'isChecked': isChecked,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> json) => ShoppingItem(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 1,
        unit: (json['unit'] as String?) ?? 'pcs',
        unitPriceRupiah: (json['unitPriceRupiah'] as num?)?.toInt() ?? 0,
        category: ShoppingCategoryX.fromName(json['category'] as String?),
        isChecked: (json['isChecked'] as bool?) ?? false,
      );
}

@immutable
class ShoppingListModel {
  const ShoppingListModel({
    required this.id,
    required this.name,
    required this.updatedAtIso,
    this.budgetRupiah,
    this.items = const [],
  });

  final String id;
  final String name;
  final String updatedAtIso;
  final int? budgetRupiah;
  final List<ShoppingItem> items;

  int get totalRupiah => items.fold<int>(0, (s, e) => s + e.subtotalRupiah);

  int get checkedRupiah => items
      .where((e) => e.isChecked)
      .fold<int>(0, (s, e) => s + e.subtotalRupiah);

  int get remainingRupiah => totalRupiah - checkedRupiah;

  int get checkedCount => items.where((e) => e.isChecked).length;

  int get totalCount => items.length;

  bool get isOverBudget =>
      budgetRupiah != null && budgetRupiah! > 0 && totalRupiah > budgetRupiah!;

  int get overBudgetAmount =>
      isOverBudget ? (totalRupiah - budgetRupiah!) : 0;

  ShoppingListModel copyWith({
    String? name,
    String? updatedAtIso,
    int? budgetRupiah,
    bool clearBudget = false,
    List<ShoppingItem>? items,
  }) {
    return ShoppingListModel(
      id: id,
      name: name ?? this.name,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      budgetRupiah: clearBudget ? null : (budgetRupiah ?? this.budgetRupiah),
      items: items ?? this.items,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'updatedAtIso': updatedAtIso,
        'budgetRupiah': budgetRupiah,
        'items': items.map((i) => i.toJson()).toList(),
      };

  factory ShoppingListModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final parsed = <ShoppingItem>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          parsed.add(ShoppingItem.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
    }
    return ShoppingListModel(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Daftar Belanja',
      updatedAtIso: (json['updatedAtIso'] as String?) ??
          DateTime.now().toIso8601String(),
      budgetRupiah: (json['budgetRupiah'] as num?)?.toInt(),
      items: parsed,
    );
  }
}

/// Formats integer Rupiah values cleanly (e.g. `Rp 75.000`).
String formatRupiah(int amount) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buf = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final fromRight = digits.length - i;
    if (i > 0 && fromRight % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return '${negative ? '-' : ''}Rp $buf';
}

/// Persistent offline Shopping Tracker service with multiple lists,
/// real-time Rupiah calculation, budget tracking, and WhatsApp share formatting.
class ShoppingService extends ChangeNotifier {
  ShoppingService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const String _storageKey = 'privytools_shopping_lists_v1';

  static final ShoppingService instance = ShoppingService();

  final DateTime Function() _clock;
  final List<ShoppingListModel> _lists = [];
  bool _loaded = false;

  bool get isLoaded => _loaded;
  List<ShoppingListModel> get lists => List.unmodifiable(_lists);

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    final prefs = await SharedPreferences.getInstance();
    _lists.clear();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              _lists.add(
                ShoppingListModel.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      } catch (_) {
        // Ignore corrupted JSON gracefully.
      }
    }

    if (_lists.isEmpty) {
      _lists.add(
        ShoppingListModel(
          id: 'default_list',
          name: 'Belanja Mingguan',
          updatedAtIso: _clock().toIso8601String(),
        ),
      );
      await _persist();
    }

    _loaded = true;
    notifyListeners();
  }

  Future<ShoppingListModel> createList({
    required String name,
    int? budgetRupiah,
  }) async {
    await load();
    final clean = name.trim().isEmpty ? 'Daftar Belanja' : name.trim();
    final created = ShoppingListModel(
      id: 'shop_${_clock().microsecondsSinceEpoch}',
      name: clean,
      budgetRupiah: (budgetRupiah != null && budgetRupiah > 0)
          ? budgetRupiah
          : null,
      updatedAtIso: _clock().toIso8601String(),
    );
    _lists.insert(0, created);
    await _persist();
    notifyListeners();
    return created;
  }

  Future<void> updateListBudget(String listId, int? budgetRupiah) async {
    await load();
    final idx = _lists.indexWhere((l) => l.id == listId);
    if (idx < 0) return;
    _lists[idx] = _lists[idx].copyWith(
      budgetRupiah: (budgetRupiah != null && budgetRupiah > 0)
          ? budgetRupiah
          : null,
      clearBudget: budgetRupiah == null || budgetRupiah <= 0,
      updatedAtIso: _clock().toIso8601String(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> deleteList(String listId) async {
    await load();
    if (_lists.length <= 1) return;
    _lists.removeWhere((l) => l.id == listId);
    await _persist();
    notifyListeners();
  }

  Future<void> addItem({
    required String listId,
    required String name,
    double quantity = 1,
    String unit = 'pcs',
    int unitPriceRupiah = 0,
    ShoppingCategory category = ShoppingCategory.sembako,
  }) async {
    await load();
    final idx = _lists.indexWhere((l) => l.id == listId);
    if (idx < 0) return;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const FormatException('Nama barang wajib diisi.');
    }

    final item = ShoppingItem(
      id: 'item_${_clock().microsecondsSinceEpoch}',
      name: cleanName,
      quantity: quantity <= 0 ? 1 : quantity,
      unit: unit,
      unitPriceRupiah: unitPriceRupiah < 0 ? 0 : unitPriceRupiah,
      category: category,
    );
    final nextItems = [item, ..._lists[idx].items];
    _lists[idx] = _lists[idx].copyWith(
      items: nextItems,
      updatedAtIso: _clock().toIso8601String(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> toggleItem(String listId, String itemId) async {
    await load();
    final idx = _lists.indexWhere((l) => l.id == listId);
    if (idx < 0) return;
    final nextItems = _lists[idx].items.map((item) {
      if (item.id == itemId) {
        return item.copyWith(isChecked: !item.isChecked);
      }
      return item;
    }).toList();
    _lists[idx] = _lists[idx].copyWith(
      items: nextItems,
      updatedAtIso: _clock().toIso8601String(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> deleteItem(String listId, String itemId) async {
    await load();
    final idx = _lists.indexWhere((l) => l.id == listId);
    if (idx < 0) return;
    final nextItems =
        _lists[idx].items.where((item) => item.id != itemId).toList();
    _lists[idx] = _lists[idx].copyWith(
      items: nextItems,
      updatedAtIso: _clock().toIso8601String(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> resetAllChecks(String listId) async {
    await load();
    final idx = _lists.indexWhere((l) => l.id == listId);
    if (idx < 0) return;
    final nextItems =
        _lists[idx].items.map((i) => i.copyWith(isChecked: false)).toList();
    _lists[idx] = _lists[idx].copyWith(
      items: nextItems,
      updatedAtIso: _clock().toIso8601String(),
    );
    await _persist();
    notifyListeners();
  }

  static String formatForWhatsApp(ShoppingListModel list) {
    final sb = StringBuffer();
    sb.writeln('*${list.name}* (PrivyTools)');
    if (list.budgetRupiah != null && list.budgetRupiah! > 0) {
      sb.writeln('Anggaran: ${formatRupiah(list.budgetRupiah!)}');
    }
    sb.writeln('');
    for (final item in list.items) {
      final box = item.isChecked ? '✅' : '⬜';
      final qtyStr = item.quantity == item.quantity.roundToDouble()
          ? item.quantity.round().toString()
          : item.quantity.toStringAsFixed(1);
      final pricePart = item.subtotalRupiah > 0
          ? ' — ${formatRupiah(item.subtotalRupiah)}'
          : '';
      sb.writeln('$box ${item.name} ($qtyStr ${item.unit})$pricePart');
    }
    sb.writeln('');
    sb.writeln('Total Belanja: ${formatRupiah(list.totalRupiah)}');
    sb.writeln(
      'Sudah Dibeli: ${formatRupiah(list.checkedRupiah)} (${list.checkedCount}/${list.totalCount} item)',
    );
    if (list.isOverBudget) {
      sb.writeln(
        '⚠️ Melebihi anggaran ${formatRupiah(list.overBudgetAmount)}',
      );
    }
    return sb.toString().trim();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_lists.map((l) => l.toJson()).toList()),
    );
  }
}
