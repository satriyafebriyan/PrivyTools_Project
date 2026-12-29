# PHASE 2 — IMAGE TOOLS

Kerjakan Phase 2 PrivyTools.

## Wajib dibaca
Baca `aturan.md`, `docs/BLUEPRINT.md`, dan `docs/ROADMAP.md`, lalu periksa implementasi Phase 1. Pertahankan seluruh fitur yang sudah berfungsi.

## Tujuan
Implementasikan Image Compressor dan Image to PDF dengan pemrosesan lokal di perangkat Android.

## Image Compressor
Implementasikan:
1. Pilih gambar dari perangkat.
2. Preview gambar dan tampilkan nama, format, ukuran awal, serta resolusi bila tersedia.
3. Sediakan pengaturan target ukuran (contoh 2 MB) dan kualitas kompresi.
4. Proses secara lokal.
5. Tampilkan ukuran sebelum/sesudah dan hasil penghematan.
6. Simpan hasil ke lokasi yang sesuai.
7. Berikan opsi membuka atau membagikan hasil bila memungkinkan.
8. Tangani file tidak valid, pembatalan, kegagalan, dan keterbatasan format.

Target ukuran adalah sasaran, bukan jaminan. Jika tidak tercapai, beri tahu pengguna dan sediakan opsi mencoba pengaturan lain.

## Image to PDF
Implementasikan:
1. Pilih satu atau beberapa gambar.
2. Preview dan tampilkan daftar gambar.
3. Atur urutan gambar.
4. Hapus gambar dari daftar sebelum konversi.
5. Buat satu PDF dari gambar terpilih secara lokal.
6. Simpan PDF ke perangkat.
7. Tampilkan nama dan ukuran file hasil.
8. Sediakan buka/bagikan jika memungkinkan.

## Ketentuan teknis
- Evaluasi package yang kompatibel dengan versi Flutter dan Android proyek.
- Kandidat: `file_picker` atau pemilih gambar yang sesuai, `flutter_image_compress`, `pdf`, `path_provider`; gunakan hanya yang diperlukan.
- Periksa dokumentasi, lisensi, dan kompatibilitas sebelum menambahkan dependency.
- Jangan mengunggah gambar ke server untuk dua fitur ini.
- Ikuti mekanisme izin Android yang sesuai versi target.
- Hindari duplikasi file dan bersihkan file sementara yang dibuat aplikasi dengan aman; jangan menghapus file sumber pengguna.

## UI/UX
Pertahankan identitas visual dan tema Phase 1. Sediakan loading/progress, empty state, error state, dan konfirmasi yang relevan.

## Pengujian
Uji JPG, PNG, gambar besar, beberapa gambar, target kompresi berbeda, PDF multipage, pembatalan pemilihan, serta kegagalan penyimpanan. Jangan mengklaim dukungan format yang belum diuji.

## Laporan
Laporkan file yang dibuat/diubah, package dan alasan pemilihannya, alur fitur, lokasi hasil, hasil pengujian, serta keterbatasan.

Jangan mengerjakan Phase 3 atau berikutnya. Berhenti dan tunggu instruksi pengguna.
