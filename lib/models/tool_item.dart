import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';

enum ToolCategory { image, document }

enum ProcessingMode { local, cloudOrLocal }

/// Metadata describing a PrivyTools utility.
@immutable
class ToolItem {
  const ToolItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.processingMode,
    required this.route,
    required this.icon,
    required this.plannedPhase,
    required this.plannedCapabilities,
    required this.privacyNote,
  });

  final String id;
  final String title;
  final String subtitle;
  final ToolCategory category;
  final ProcessingMode processingMode;
  final String route;
  final IconData icon;
  final String plannedPhase;
  final List<String> plannedCapabilities;
  final String privacyNote;

  String get categoryLabel =>
      category == ToolCategory.image ? 'Image Tools' : 'Document Tools';

  String get processingLabel => processingMode == ProcessingMode.local
      ? AppConstants.localProcessingLabel
      : AppConstants.cloudOrLocalLabel;
}

/// Static catalog of all eight PrivyTools utilities.
class ToolCatalog {
  const ToolCatalog._();

  static const ToolItem imageCompressor = ToolItem(
    id: 'image_compressor',
    title: 'Kompres Gambar',
    subtitle: 'Kecilkan ukuran gambar secara lokal dengan target ukuran & kualitas.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.local,
    route: '/tools/compressor',
    icon: Icons.compress_rounded,
    plannedPhase: 'Image Tools',
    plannedCapabilities: [
      'Pilih gambar langsung dari perangkat',
      'Kompres menuju target ukuran (mis. < 2 MB)',
      'Atur kualitas kompresi dan format output',
      'Bandingkan ukuran sebelum & sesudah',
    ],
    privacyNote:
        'Diproses 100% di perangkat Anda tanpa upload ke server.',
  );

  static const ToolItem imageToPdf = ToolItem(
    id: 'image_to_pdf',
    title: 'Gambar ke PDF',
    subtitle: 'Gabungkan satu atau banyak foto menjadi satu PDF offline.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.local,
    route: '/tools/image-to-pdf',
    icon: Icons.picture_as_pdf_rounded,
    plannedPhase: 'Image Tools',
    plannedCapabilities: [
      'Pilih banyak gambar sekaligus',
      'Susun ulang urutan halaman atau hapus foto',
      'Gabungkan semua gambar menjadi 1 file PDF',
      'Simpan, buka, atau bagikan PDF',
    ],
    privacyNote:
        'Diproses 100% offline di perangkat Anda.',
  );

  static const ToolItem backgroundRemover = ToolItem(
    id: 'background_remover',
    title: 'Ubah Background',
    subtitle: 'Hapus atau ganti latar belakang foto dengan warna pas foto atau gambar.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.cloudOrLocal,
    route: '/tools/background-remover',
    icon: Icons.auto_fix_high_rounded,
    plannedPhase: 'Image Tools',
    plannedCapabilities: [
      'Hapus latar subjek manusia 100% offline via Google ML Kit',
      'Ganti warna solid (Merah/Biru/Putih) + nada gelap/terang',
      'Ganti dengan gambar latar kustom & perbandingan geser',
    ],
    privacyNote:
        'Mode ML Kit & Lokal berjalan 100% offline. Cloud AI opsional meminta izin upload.',
  );

  static const ToolItem wordToPdf = ToolItem(
    id: 'word_to_pdf',
    title: 'Word ke PDF',
    subtitle: 'Konversi DOCX ke PDF lewat Ultra HD (ConvertAPI) atau mode Lokal offline.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.cloudOrLocal,
    route: '/tools/word-to-pdf',
    icon: Icons.description_rounded,
    plannedPhase: 'Document Tools',
    plannedCapabilities: [
      'Mode Ultra HD (ConvertAPI 98–100%, 3×/hari atau API pribadi)',
      'Mode Lokal Offline dengan WebView HTML+CSS di Android',
      'Validasi arsip DOCX, progres, dan pembatalan',
    ],
    privacyNote:
        'Mode Lokal berjalan 100% offline. Mode Cloud meminta persetujuan upload.',
  );

  static const ToolItem imageResizer = ToolItem(
    id: 'image_resizer',
    title: 'Ubah Ukuran Foto',
    subtitle: 'Atur resolusi pixel, rasio, preset pas foto (3×4, 4×6), dan format JPG/PNG/WebP.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.local,
    route: '/tools/image-resizer',
    icon: Icons.photo_size_select_large_rounded,
    plannedPhase: 'Image Tools',
    plannedCapabilities: [
      'Atur lebar & tinggi pixel dengan kunci rasio',
      'Preset pas foto (2×3, 3×4, 4×6) dan rasio (1:1, 4:5, 16:9)',
      'Ubah format gambar ke JPG, PNG, atau WebP',
    ],
    privacyNote:
        'Diproses 100% lokal di perangkat Anda tanpa koneksi internet.',
  );

  static const ToolItem ocrText = ToolItem(
    id: 'ocr_text',
    title: 'Foto ke Teks (OCR)',
    subtitle: 'Ekstrak dan salin teks dari foto dokumen, buku, atau catatan secara offline.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.local,
    route: '/tools/ocr',
    icon: Icons.document_scanner_outlined,
    plannedPhase: 'Document Tools',
    plannedCapabilities: [
      'Deteksi teks offline menggunakan Google ML Kit di Android',
      'Edit hasil teks, salin ke clipboard, bagikan, atau simpan .txt',
      'Cocok untuk materi kuliah, buku cetak, struk, dan dokumen',
    ],
    privacyNote:
        'Pengenalan teks berjalan 100% offline di perangkat Anda.',
  );

  static const ToolItem documentScanner = ToolItem(
    id: 'document_scanner',
    title: 'Scan Dokumen',
    subtitle: 'Scan KTP, KK, ijazah & berkas dengan crop otomatis, filter B&W, dan ekspor PDF.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.local,
    route: '/tools/document-scanner',
    icon: Icons.scanner_rounded,
    plannedPhase: 'Document Tools',
    plannedCapabilities: [
      'Auto-detect pinggir kertas, auto-crop & perspective correction (ML Kit)',
      'Filter hitam putih / kontras dokumen untuk KTP, KK, dan ijazah',
      'Multi-halaman dan ekspor langsung menjadi PDF lokal',
    ],
    privacyNote:
        'Pemindaian dokumen dan pembuatan PDF berjalan 100% di perangkat Anda.',
  );

  static const ToolItem qrTools = ToolItem(
    id: 'qr_tools',
    title: 'QR Tools',
    subtitle: 'Buat QR Code (Teks, URL, Wi-Fi) dan scan QR langsung lewat kamera offline.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.local,
    route: '/tools/qr-tools',
    icon: Icons.qr_code_scanner_rounded,
    plannedPhase: 'Utility Tools',
    plannedCapabilities: [
      'Buat QR Code dari Teks, URL/Link, atau Wi-Fi rumah',
      'Simpan gambar QR PNG & bagikan langsung',
      'Scan QR lewat kamera atau gambar galeri 100% offline',
    ],
    privacyNote:
        'Pembuatan & pemindaian QR berjalan 100% lokal tanpa internet.',
  );

  static const ToolItem notes = ToolItem(
    id: 'notes',
    title: 'Note / Catatan',
    subtitle: 'Catatan offline dengan checklist, kunci PIN privat, ekspor PDF & simpan dari OCR.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.local,
    route: '/tools/notes',
    icon: Icons.article_outlined,
    plannedPhase: 'Productivity Tools',
    plannedCapabilities: [
      'Catatan teks & checklist tugas yang tersimpan permanen offline',
      'Kunci catatan privat menggunakan PIN lokal di perangkat',
      'Ekspor catatan langsung ke PDF & terima teks dari OCR',
    ],
    privacyNote:
        'Semua catatan dan PIN disimpan 100% lokal di perangkat Anda.',
  );

  static const ToolItem shopping = ToolItem(
    id: 'shopping',
    title: 'Catat Belanja',
    subtitle: 'Daftar belanja checklist dengan hitung total Rupiah otomatis, budget & bagikan ke WA.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.local,
    route: '/tools/shopping',
    icon: Icons.fact_check_outlined,
    plannedPhase: 'Productivity Tools',
    plannedCapabilities: [
      'Multi-daftar belanja yang tersimpan permanen offline',
      'Hitung total Rupiah otomatis, progress belanja, & peringatan anggaran',
      'Reset centang untuk belanja rutin & salin daftar rapi ke WhatsApp',
    ],
    privacyNote:
        'Semua daftar belanja dan anggaran disimpan 100% lokal di perangkat Anda.',
  );

  static const List<ToolItem> all = [
    documentScanner,
    ocrText,
    imageCompressor,
    imageToPdf,
    backgroundRemover,
    wordToPdf,
    imageResizer,
    qrTools,
    notes,
    shopping,
  ];

  static List<ToolItem> get imageTools =>
      all.where((tool) => tool.category == ToolCategory.image).toList();

  static List<ToolItem> get documentTools =>
      all.where((tool) => tool.category == ToolCategory.document).toList();
}
