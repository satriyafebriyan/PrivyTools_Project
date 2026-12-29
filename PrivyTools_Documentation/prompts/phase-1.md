# PHASE 1 — FOUNDATION & UI

Kerjakan Phase 1 PrivyTools.

## Wajib dibaca
Baca seluruh isi:
1. `aturan.md`
2. `docs/BLUEPRINT.md`
3. `docs/ROADMAP.md`

Patuhi dokumen tersebut. Periksa kondisi proyek yang ada sebelum mengubah apa pun.

## Tujuan
Membangun fondasi Flutter, navigasi, sistem tema, dan seluruh tampilan awal aplikasi. Phase ini hanya UI dan fondasi; belum mengimplementasikan pemrosesan gambar/dokumen atau API.

## Tugas
1. Periksa proyek Flutter, versi toolchain yang tersedia, struktur, dan file yang sudah ada.
2. Jangan membuat ulang proyek atau menimpa file tanpa memeriksa kondisi yang ada.
3. Susun struktur feature-based sesuai BLUEPRINT secara wajar.
4. Siapkan entry point aplikasi dan konfigurasi Material Design 3.
5. Implementasikan tema Dark Mode, Light Mode, dan System Default.
6. Dark Mode menjadi pilihan awal saat belum ada preferensi tersimpan.
7. Simpan pilihan tema secara lokal dan terapkan langsung tanpa restart.
8. Buat Home dengan branding PrivyTools, hero “Your Files, Your Privacy.”, deskripsi, dan empat kartu fitur.
9. Kelompokkan kartu menjadi Image Tools dan Document Tools.
10. Tampilkan label pemrosesan yang jujur: LOCAL PROCESSING atau CLOUD / LOCAL sesuai rencana.
11. Buat navigasi bawah Home, History, Settings.
12. Buat placeholder untuk Image Compressor, Image to PDF, Background Remover, dan Word to PDF.
13. Buat History empty state “No conversion history yet”.
14. Buat Settings dengan pilihan tema dan informasi aplikasi.

## Desain
- Premium modern, minimalis, profesional.
- Ikuti palet dan spesifikasi `docs/BLUEPRINT.md`.
- Perhatikan ukuran layar, safe area, scrolling, dan overflow.
- Light Mode harus dirancang secara sengaja, bukan sekadar inversi warna.
- Gunakan komponen reusable jika memang membantu.

## Batasan
- Jangan implementasikan kompresi gambar.
- Jangan implementasikan pembuatan PDF.
- Jangan implementasikan DOCX to PDF.
- Jangan integrasikan AI/API.
- Jangan membuat tombol palsu yang mengklaim pemrosesan berhasil.
- Jangan mengerjakan Phase 2 atau berikutnya.

## Pengujian dan laporan
Jalankan pemeriksaan yang sesuai dan, jika lingkungan memungkinkan, jalankan aplikasi.
Verifikasi navigasi, seluruh halaman, pergantian tema, dan persistensi tema.
Laporkan:
- Struktur folder.
- File yang dibuat/diubah.
- Dependency yang ditambahkan beserta alasan.
- Fitur yang selesai.
- Pengujian dan hasilnya.
- Kendala yang belum terselesaikan.

Berhenti setelah Phase 1. Tunggu instruksi pengguna.
