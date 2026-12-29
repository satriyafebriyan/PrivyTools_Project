# PHASE 5 — FINISHING, HISTORY & TESTING

Kerjakan Phase 5 PrivyTools.

## Wajib dibaca
Baca `aturan.md`, `docs/BLUEPRINT.md`, dan `docs/ROADMAP.md`. Audit hasil Phase 1–4 sebelum melakukan perubahan. Pertahankan seluruh fitur yang sudah berfungsi.

## Tujuan
Menyelesaikan integrasi riwayat, memeriksa privasi, melakukan pengujian menyeluruh, memperbaiki masalah, dan menyiapkan APK Android bila memungkinkan.

## 1. Integrasi History
Pastikan riwayat mencatat:
- Nama file.
- Jenis proses.
- Waktu proses.
- Status (berhasil/gagal/dibatalkan jika dicatat).
- Lokasi file hasil bila ada.
- Ukuran file bila relevan.

Fitur:
- Urutkan berdasarkan waktu.
- Lihat detail.
- Buka atau bagikan hasil jika file masih tersedia.
- Hapus satu entri.
- Hapus seluruh riwayat dengan konfirmasi.

Ketentuan:
- Setiap fitur mencatat hasil dengan status yang benar.
- Jangan mencatat proses gagal sebagai berhasil.
- Periksa keberadaan file sebelum membuka.
- Menghapus metadata riwayat tidak boleh otomatis menghapus file hasil. Jika ingin menyediakan penghapusan file, minta konfirmasi terpisah.

## 2. Pemeriksaan Settings dan Privasi
- Pastikan pilihan tema tetap tersimpan.
- Pastikan informasi aplikasi benar.
- Jelaskan fitur yang lokal dan fitur yang menggunakan cloud.
- Pastikan pengguna menyetujui upload sebelum file dikirim.
- Jangan menyimpan isi gambar/dokumen dalam riwayat jika tidak diperlukan.
- Jangan mengirim riwayat ke server tanpa kebutuhan dan persetujuan.

## 3. Audit UI/UX
Periksa Home, seluruh halaman fitur, History, dan Settings.
- Tidak ada overflow.
- Tidak ada tombol yang tidak berfungsi.
- Navigasi konsisten.
- Dark/Light/System theme konsisten.
- Loading, empty state, error state, dan validasi tersedia.
- Tampilan nyaman pada ukuran layar Android yang relevan.

## 4. Audit kode dan keamanan
Periksa error/warning, duplikasi, import tidak terpakai, dependency, file sementara, konfigurasi Android, serta credential.
Pastikan tidak ada API key/token rahasia dalam source code, APK configuration, atau repository.
Lakukan perubahan sekecil mungkin dan jelaskan dampak perubahan.

## 5. Pengujian menyeluruh
Uji:
1. Image Compressor.
2. Image to PDF.
3. Word to PDF.
4. Background Remover.
5. History dan pembukaan file hasil.
6. Penghapusan metadata riwayat.
7. Persistensi tema setelah aplikasi ditutup/dibuka.
8. Pembatalan, file tidak valid, kegagalan penyimpanan, offline, dan API error.

Bedakan dengan jelas pengujian yang benar-benar dijalankan dan yang belum dapat dilakukan.

## 6. Build APK
Sebelum build:
- Pastikan direktori kerja benar.
- Periksa kapasitas disk.
- Periksa konfigurasi Android dan toolchain yang ada.
- Pastikan tidak ada proses Gradle lain berjalan.
- Jika ruang kosong kurang dari 10 GB, hentikan build besar dan laporkan.
- Hindari `flutter clean` tanpa alasan teknis.
- Jangan memperbarui toolchain otomatis.

Jika semua kondisi memungkinkan, buat APK release. Jangan mengklaim APK berhasil jika build gagal. Laporkan pesan error sebenarnya dan lokasi APK hanya jika benar-benar terbentuk.

## 7. Laporan akhir
Laporkan:
- Fitur yang selesai.
- Integrasi History.
- Hasil pengujian per fitur.
- Bug yang ditemukan dan diperbaiki.
- Keterbatasan yang tersisa.
- Dependency utama.
- Status keamanan dan privasi.
- Status build APK dan lokasi file jika berhasil.

Jangan melakukan perubahan besar atau menghapus file untuk mengejar build yang berhasil tanpa persetujuan. Setelah laporan, berhenti dan tunggu instruksi pengguna.
