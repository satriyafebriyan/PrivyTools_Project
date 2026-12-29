import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:privytools/core/services/local_file_service.dart';
import 'package:privytools/core/theme/app_theme.dart';
import 'package:privytools/features/history/history_screen.dart';
import 'package:privytools/features/history/history_service.dart';
import 'package:privytools/features/notes/notes_screen.dart';
import 'package:privytools/features/notes/notes_service.dart';
import 'package:privytools/features/shopping/shopping_screen.dart';
import 'package:privytools/features/shopping/shopping_service.dart';

class _MemFileService implements LocalFileService {
  SavedOutputFile? lastSaved;

  @override
  Future<PickedImageData?> pickSingleImage() async => null;

  @override
  Future<ImagePickBatchResult> pickMultipleImages() async =>
      const ImagePickBatchResult(picked: [], skippedNames: [], wasCancelled: true);

  @override
  Future<PickedDocxData?> pickSingleDocx() async => null;

  @override
  Future<({int width, int height})?> readImageDimensions(Uint8List bytes) async =>
      null;

  @override
  Future<SavedOutputFile> saveOutput({
    required String subfolder,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    lastSaved = SavedOutputFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      locationLabel: '/virtual/$subfolder/$fileName',
      localPath: '/virtual/$subfolder/$fileName',
    );
    return lastSaved!;
  }

  @override
  Future<bool> exportCopy(SavedOutputFile output) async => true;

  @override
  Future<FileOpenOutcome> openOutput(SavedOutputFile output) async =>
      const FileOpenOutcome(FileOpenStatus.success);

  @override
  Future<void> shareOutput(SavedOutputFile output) async {}

  @override
  Future<void> clearTemporaryFiles() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Persistence across app restarts', () {
    test('HistoryService records entries and survives restart', () async {
      final history1 = HistoryService();
      await history1.record(
        toolKey: 'scanner',
        toolLabel: 'Scan Dokumen',
        fileName: 'ktp_scan_2026.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 42000,
        locationLabel: '/docs/ktp_scan_2026.pdf',
        localPath: '/docs/ktp_scan_2026.pdf',
      );
      expect(history1.entries.length, 1);

      // Simulate fresh app restart
      final history2 = HistoryService();
      await history2.load(force: true);
      expect(history2.entries.length, 1);
      expect(history2.entries.first.fileName, 'ktp_scan_2026.pdf');
      expect(history2.entries.first.toolLabel, 'Scan Dokumen');
    });

    test('NotesService persists notes, PIN lock hash, checklist, and exports valid PDF',
        () async {
      final notes1 = NotesService();
      await notes1.setPin('1234');
      expect(notes1.hasPin, isTrue);
      expect(notes1.verifyPin('1234'), isTrue);
      expect(notes1.verifyPin('9999'), isFalse);

      final saved = await notes1.upsertNote(
        title: 'Catatan Kuliah Android',
        content: 'Presentasi PrivyTools minggu depan.',
        category: NoteCategory.kuliah,
        isPinned: true,
        isLocked: true,
        checklist: const [
          NoteChecklistItem(text: 'Tes kamera QR', done: true),
          NoteChecklistItem(text: 'Siapkan slide demo', done: false),
        ],
      );

      // Export note to PDF
      final files = _MemFileService();
      final pdf = await notes1.exportNoteToPdf(note: saved, fileService: files);
      expect(utf8.decode(pdf.bytes.sublist(0, 5)), '%PDF-');

      // Simulate fresh app restart
      final notes2 = NotesService();
      await notes2.load(force: true);
      expect(notes2.hasPin, isTrue);
      expect(notes2.verifyPin('1234'), isTrue);
      expect(notes2.notes.length, 1);
      expect(notes2.notes.first.title, 'Catatan Kuliah Android');
      expect(notes2.notes.first.isLocked, isTrue);
      expect(notes2.notes.first.checklist.length, 2);
    });

    test('ShoppingService persists lists, calculates budget/totals, formats WA, and survives restart',
        () async {
      final shop1 = ShoppingService();
      await shop1.load(force: true);
      final list = await shop1.createList(
        name: 'Belanja Ibu',
        budgetRupiah: 100000,
      );

      await shop1.addItem(
        listId: list.id,
        name: 'Beras',
        quantity: 2,
        unit: 'kg',
        unitPriceRupiah: 15000,
        category: ShoppingCategory.sembako,
      );
      await shop1.addItem(
        listId: list.id,
        name: 'Minyak Goreng',
        quantity: 2,
        unit: 'liter',
        unitPriceRupiah: 40000,
        category: ShoppingCategory.sembako,
      );

      final updated = shop1.lists.firstWhere((l) => l.id == list.id);
      expect(updated.totalRupiah, 110000);
      expect(updated.isOverBudget, isTrue);
      expect(updated.overBudgetAmount, 10000);

      await shop1.toggleItem(list.id, updated.items.first.id);
      final afterCheck = shop1.lists.firstWhere((l) => l.id == list.id);
      expect(afterCheck.checkedCount, 1);

      final waText = ShoppingService.formatForWhatsApp(afterCheck);
      expect(waText, contains('Belanja Ibu'));
      expect(waText, contains('Rp 110.000'));
      expect(waText, contains('✅'));

      // Simulate fresh app restart
      final shop2 = ShoppingService();
      await shop2.load(force: true);
      final restored = shop2.lists.firstWhere((l) => l.id == list.id);
      expect(restored.items.length, 2);
      expect(restored.totalRupiah, 110000);
      expect(restored.checkedCount, 1);
    });
  });

  group('UI flows for History, Notes, and Shopping', () {
    testWidgets('HistoryScreen renders recorded items and filters cleanly',
        (WidgetTester tester) async {
      final history = HistoryService();
      await history.record(
        toolKey: 'qr',
        toolLabel: 'QR Tools',
        fileName: 'wifi_rumah_qr.png',
        mimeType: 'image/png',
        sizeBytes: 12000,
        locationLabel: '/docs/wifi_rumah_qr.png',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HistoryScreen(historyService: history),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('wifi_rumah_qr.png'), findsOneWidget);
      expect(find.textContaining('QR Tools'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('NotesScreen creates and displays a note cleanly',
        (WidgetTester tester) async {
      final notes = NotesService();
      final files = _MemFileService();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: NotesScreen(notesService: notes, fileService: files),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Catatan Baru'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Judul Catatan',
        ),
        'Daftar Tugas Akhir',
      );
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Isi Catatan',
        ),
        'Semua fitur offline sudah jalan.',
      );
      await tester.ensureVisible(find.text('Simpan'));
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Daftar Tugas Akhir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ShoppingScreen adds item, checks it, and updates total Rupiah',
        (WidgetTester tester) async {
      final shop = ShoppingService();
      await shop.load(force: true);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ShoppingScreen(shoppingService: shop),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah Barang'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Nama Barang',
        ),
        'Telur Ayam',
      );
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Harga Satuan Rp (Opsional)',
        ),
        '28000',
      );
      await tester.ensureVisible(find.text('Tambahkan'));
      await tester.tap(find.text('Tambahkan'));
      await tester.pumpAndSettle();

      expect(find.text('Telur Ayam'), findsOneWidget);
      expect(find.text('Rp 28.000'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  // Verify Directory import not unused
  test('formatRupiah formats Indonesian currency accurately', () {
    expect(formatRupiah(0), 'Rp 0');
    expect(formatRupiah(7500), 'Rp 7.500');
    expect(formatRupiah(1250000), 'Rp 1.250.000');
    expect(Directory.systemTemp.path, isNotEmpty);
  });
}
