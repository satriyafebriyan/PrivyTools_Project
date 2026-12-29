# ROADMAP — PRIVYTOOLS

Roadmap ini membagi pengembangan menjadi lima phase. Selesaikan dan periksa satu phase sebelum memulai phase berikutnya.

## Phase 1 — Foundation & UI
**Target:** fondasi aplikasi dan seluruh tampilan awal.
- Periksa proyek Flutter.
- Susun struktur folder dan konfigurasi dasar.
- Implementasikan Material Design 3.
- Buat Dark Mode, Light Mode, System Default, dan penyimpanan preferensi.
- Buat Home, navigasi Home/History/Settings, halaman Settings, History empty state, dan placeholder empat fitur.
- Belum ada pemrosesan file atau integrasi API.
**Kriteria selesai:** aplikasi dapat dijalankan; navigasi dan tema berfungsi serta tersimpan.

## Phase 2 — Image Tools
**Target:** dua fitur gambar yang diproses lokal.
- Image Compressor.
- Image to PDF.
- Pemilihan file, preview, validasi, progress, hasil, penyimpanan, dan error handling.
**Kriteria selesai:** kedua alur diuji pada perangkat/emulator Android dan hasil tersimpan dengan benar.

## Phase 3 — Word to PDF
**Target:** konversi DOCX menjadi PDF.
- Riset package/API dan kompatibilitas.
- Pilih pendekatan lokal atau cloud berdasarkan kelayakan.
- Implementasikan pemilihan, validasi, konfirmasi upload bila cloud, konversi, penyimpanan, dan penanganan error.
**Kriteria selesai:** dokumen uji berhasil dikonversi dan keterbatasannya terdokumentasi.

## Phase 4 — Background Remover
**Target:** penghapusan background gambar dengan AI.
- Riset solusi lokal/API dan free tier terkini.
- Implementasikan pemilihan gambar, persetujuan upload, proses, preview hasil, dan penyimpanan.
- Tangani jaringan gagal, API error, kuota habis, dan format tidak didukung.
**Kriteria selesai:** alur berhasil diuji; kebutuhan internet, biaya/kuota, dan privasi dijelaskan.

## Phase 5 — Finishing & Testing
**Target:** integrasi riwayat, pemeriksaan menyeluruh, dan persiapan APK.
- Integrasikan History untuk seluruh fitur.
- Periksa Settings dan privasi.
- Uji semua fitur dan kondisi gagal.
- Perbaiki bug, overflow, dan error.
- Periksa keamanan, dependency, dan konfigurasi Android.
- Build APK jika kondisi memungkinkan.
**Kriteria selesai:** laporan pengujian dan status APK tersedia.

## Aturan perpindahan phase
- Jangan memulai phase berikutnya sebelum pengguna memeriksa hasil phase aktif.
- Jangan menghapus atau merusak fitur phase sebelumnya.
- Jika ada hambatan teknis, jelaskan pilihan dan minta keputusan sebelum mengubah ruang lingkup.
