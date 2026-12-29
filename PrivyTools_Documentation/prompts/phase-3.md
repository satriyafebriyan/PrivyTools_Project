# PHASE 3 — WORD TO PDF

Kerjakan Phase 3 PrivyTools.

## Wajib dibaca
Baca `aturan.md`, `docs/BLUEPRINT.md`, dan `docs/ROADMAP.md`. Periksa hasil Phase 1 dan Phase 2 serta pertahankan semua fitur yang telah berfungsi.

## Tujuan
Implementasikan konversi dokumen DOCX menjadi PDF pada Android.

## Riset sebelum implementasi
Sebelum memilih solusi:
1. Periksa opsi package Flutter/Dart untuk membaca atau mengonversi DOCX.
2. Periksa kompatibilitas dengan versi Flutter, Android, dan toolchain proyek.
3. Evaluasi apakah format teks, heading, bold/italic, daftar, tabel, gambar, dan page break dapat dipertahankan.
4. Evaluasi alternatif layanan cloud, dokumentasi API, privasi, biaya, dan free tier terkini.
5. Pilih solusi yang realistis. Jangan mengarang kemampuan package atau layanan.
6. Sampaikan pilihan dan keterbatasan secara ringkas sebelum perubahan besar atau integrasi layanan berbayar.

## Alur fitur
1. Pilih file DOCX dari perangkat.
2. Validasi ekstensi dan, bila memungkinkan, struktur file.
3. Tampilkan nama dan ukuran file.
4. Jelaskan apakah pemrosesan lokal atau cloud.
5. Jika cloud, minta persetujuan eksplisit sebelum mengunggah.
6. Tampilkan progress dan status.
7. Simpan PDF hasil ke perangkat.
8. Tampilkan nama, ukuran, dan lokasi hasil.
9. Sediakan buka/bagikan jika memungkinkan.
10. Tangani file rusak, format tidak didukung, jaringan gagal, API error, kuota habis, dan pembatalan.

## Keamanan
- Jangan menanamkan API key rahasia di source code atau APK.
- Jangan commit credential atau token.
- Jangan mengunggah dokumen tanpa persetujuan.
- Jelaskan bahwa layanan pihak ketiga dapat menerima dan memproses dokumen.
- Untuk prototipe, jelaskan mekanisme credential yang aman dan batasannya. Untuk aplikasi publik, rekomendasikan backend proxy.
- Jangan menyimpan dokumen pengguna lebih lama dari yang diperlukan.

## Kualitas hasil
Utamakan mempertahankan paragraf, heading, bold/italic, daftar, tabel sederhana, dan pemisahan halaman sejauh solusi memungkinkan. Jangan menjanjikan kesetaraan sempurna dengan Microsoft Word.

## Pengujian
Uji DOCX sederhana, beberapa halaman, format teks, daftar, tabel, gambar jika didukung, file rusak, dan kondisi offline/API gagal.

## Laporan
Jelaskan solusi dan alasan pemilihan, package/API, biaya atau kuota yang telah diverifikasi beserta sumber/dokumentasinya, keterbatasan, file yang berubah, dan hasil pengujian.

Jangan mengerjakan Phase 4 atau berikutnya. Berhenti dan tunggu instruksi pengguna.
