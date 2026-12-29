import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:privytools/app/app.dart';
import 'package:privytools/core/constants/app_constants.dart';
import 'package:privytools/core/theme/theme_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<ThemeController> createLoadedController() async {
    final controller = ThemeController();
    await controller.load();
    return controller;
  }

  testWidgets('Splash screen displays centered icon, PrivyTools by Satriya Febriyan, and transitions to Home',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text('by Satriya Febriyan'), findsOneWidget);
    expect(find.text('Memuat aplikasi...'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Still on Splash at ~2.3 seconds (5-second total splash duration).
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('by Satriya Febriyan'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Pilih alat yang Anda butuhkan'), findsOneWidget);
    expect(find.text('Semua Alat Utilitas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Splash screen adapts cleanly to Dark Mode without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createLoadedController();
    await controller.setThemeMode(ThemeMode.dark);
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('by Satriya Febriyan'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(find.text('Pilih alat yang Anda butuhkan'), findsOneWidget);
  });

  testWidgets('Defaults to Light Mode when no theme preference is stored',
      (WidgetTester tester) async {
    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();

    final materialApp =
        tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.light);
  });

  testWidgets('Home displays Opsi 3 Bento Dashboard with all 8 tools and upcoming preview',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text('Offline & Secure'), findsOneWidget);
    expect(find.text('Pilih alat yang Anda butuhkan'), findsOneWidget);

    // 2 Featured Bento cards
    expect(find.text('Scan Dokumen'), findsOneWidget);
    expect(find.text('BARU'), findsOneWidget);
    expect(find.text('Foto ke Teks (OCR)'), findsOneWidget);
    expect(find.text('AI OFFLINE'), findsOneWidget);

    // 6 Squircle grid tools
    expect(find.text('Semua Alat Utilitas'), findsOneWidget);
    expect(find.text('Kompres Gambar'), findsOneWidget);
    expect(find.text('Gambar ke PDF'), findsOneWidget);
    expect(find.text('Ubah Background'), findsOneWidget);
    expect(find.text('Word ke PDF'), findsOneWidget);
    expect(find.text('Ubah Ukuran'), findsOneWidget);
    expect(find.text('QR Tools'), findsOneWidget);

    // Active productivity tools
    expect(find.text('Alat Produktivitas'), findsOneWidget);
    expect(find.text('Note / Catatan'), findsOneWidget);
    expect(find.text('Catat Belanja'), findsOneWidget);
    expect(find.text('Privat'), findsOneWidget);
    expect(find.text('Budget'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact viewport renders without overflow across core tabs',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop web viewport renders cleanly without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();

    expect(find.text('Scan Dokumen'), findsOneWidget);
    expect(find.text('Foto ke Teks (OCR)'), findsOneWidget);
    expect(find.text('Kompres Gambar'), findsOneWidget);
    expect(find.text('Gambar ke PDF'), findsOneWidget);
    expect(find.text('Ubah Background'), findsOneWidget);
    expect(find.text('Word ke PDF'), findsOneWidget);
    expect(find.text('Ubah Ukuran'), findsOneWidget);
    expect(find.text('QR Tools'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bottom navigation switches between Beranda, Riwayat, and Pengaturan',
      (WidgetTester tester) async {
    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text(AppConstants.emptyHistoryMessage), findsOneWidget);

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.text('Light Mode'), findsOneWidget);
    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('System Default'), findsOneWidget);

    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih alat yang Anda butuhkan'), findsOneWidget);
  });

  testWidgets('All 8 tool cards navigate to their tool screens and productivity shows coming soon',
      (WidgetTester tester) async {
    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();

    final tools = [
      ('Scan Dokumen', 'Scan Otomatis (Kamera AI)'),
      ('Foto ke Teks (OCR)', 'Ambil teks dari foto dokumen'),
      ('Kompres Gambar', 'Select an image to compress'),
      ('Gambar ke PDF', 'Select one or more images'),
      ('Ubah Background', 'Select an image to edit background'),
      ('Word ke PDF', 'Select a DOCX document to convert'),
      ('Ubah Ukuran', 'Pilih foto untuk diubah ukurannya'),
      ('QR Tools', 'Jenis Konten QR'),
      ('Note / Catatan', 'Catatan Baru'),
      ('Catat Belanja', 'Tambah Barang'),
    ];

    for (final (title, expectedText) in tools) {
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();

      expect(find.text(expectedText), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Theme changes apply immediately and persist across restarts',
      (WidgetTester tester) async {
    final controller = await createLoadedController();
    await tester.pumpWidget(PrivyToolsApp(themeController: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    // Switch to Dark Mode
    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();

    var materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);

    // Switch to System Default
    await tester.tap(find.text('System Default'));
    await tester.pumpAndSettle();

    materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.system);

    final restartedController = await createLoadedController();
    expect(restartedController.themeMode, ThemeMode.system);
  });
}
