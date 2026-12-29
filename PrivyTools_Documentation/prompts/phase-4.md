# PHASE 4 — AI BACKGROUND REMOVER

Kerjakan Phase 4 PrivyTools.

## Wajib dibaca
Baca `aturan.md`, `docs/BLUEPRINT.md`, dan `docs/ROADMAP.md`. Periksa seluruh hasil Phase 1–3 dan jangan merusak fitur yang sudah berfungsi.

## Tujuan
Implementasikan penghapusan background gambar menggunakan solusi AI yang realistis.

## Riset sebelum implementasi
Evaluasi:
1. API background removal yang tersedia.
2. Alternatif pemrosesan lokal jika layak.
3. Dokumentasi resmi, format input/output, batas ukuran/resolusi.
4. Harga, kuota gratis, dan batas free tier terkini.
5. Kebijakan privasi, retensi file, dan ketentuan penggunaan.
6. Kompatibilitas integrasi dengan Flutter Android.

Verifikasi informasi dari dokumentasi resmi terbaru. Jangan mengasumsikan kuota gratis akan selalu tersedia. Jika perlu akun/API key atau backend, jelaskan konsekuensi dan minta keputusan sebelum membuat integrasi yang memerlukan credential atau biaya.

## Alur fitur
1. Pilih gambar dari perangkat.
2. Tampilkan preview dan informasi file.
3. Jelaskan jika gambar akan dikirim ke layanan pihak ketiga.
4. Minta persetujuan eksplisit sebelum upload.
5. Kirim gambar setelah pengguna menyetujui.
6. Tampilkan progress.
7. Tampilkan hasil dan perbandingan sebelum/sesudah.
8. Sediakan simpan hasil.
9. Jika didukung, sediakan background transparan atau pilihan warna.
10. Tangani jaringan gagal, API error, kuota habis, format tidak didukung, dan pembatalan.

## Keamanan
- Jangan menanamkan API key rahasia langsung ke source code atau APK.
- Jangan commit credential.
- Jangan upload tanpa persetujuan.
- Jangan mengklaim pemrosesan offline jika menggunakan cloud.
- Minimalkan retensi file pada layanan eksternal dan jelaskan bila retensi dikendalikan penyedia.
- Jangan mengunduh model AI besar secara otomatis ke perangkat.

## UI/UX
Pertahankan desain PrivyTools. Tampilkan status koneksi atau kebutuhan internet secara jelas. Sediakan loading, error, retry yang aman, dan empty state.

## Pengujian
Uji foto manusia, objek tunggal, latar kompleks, resolusi berbeda, tanpa internet, API error, kuota habis, dan penyimpanan hasil. Catat batasan kualitas.

## Laporan
Jelaskan solusi, alasan pemilihan, sumber resmi untuk harga/kuota, apakah lokal/cloud, keamanan credential, file yang diubah, dan hasil pengujian.

Jangan mengerjakan Phase 5. Berhenti dan tunggu instruksi pengguna.
