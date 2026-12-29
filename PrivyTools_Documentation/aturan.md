# ATURAN PENGEMBANGAN PRIVYTOOLS

Dokumen ini adalah aturan wajib untuk setiap AI coding agent atau developer yang mengerjakan PrivyTools.

## 1. Identitas Proyek
- Nama: PrivyTools.
- Platform: Android.
- Framework: Flutter.
- Bahasa: Dart.
- Fokus: aplikasi utilitas gambar dan dokumen.
- Prioritas: solusi gratis (free-first), stabil, aman, dan mudah dipelihara.
- Pemrosesan menggunakan pendekatan hybrid: lokal untuk fitur yang memungkinkan dan cloud hanya jika diperlukan.

## 2. Aturan Keselamatan File, Proyek, dan SSD
- Jangan menghapus file di luar folder proyek.
- Jangan menimpa file yang sudah ada sebelum memeriksa isinya dan menjelaskan dampaknya.
- Dilarang melakukan penghapusan massal atau perintah destruktif tanpa persetujuan eksplisit.
- Jangan menghapus Flutter SDK, Android SDK, Java SDK, Gradle, cache sistem, atau konfigurasi Windows.
- Jangan memindahkan folder proyek atau SDK secara otomatis.
- Jangan mengubah registry, environment variable, TRIM, pengaturan SSD, atau konfigurasi sistem.
- Jangan menjalankan benchmark/stress test SSD atau defragmentasi paksa.
- Jangan menonaktifkan Windows Defender, antivirus, atau firewall.
- Hindari perintah administrator kecuali benar-benar diperlukan.
- Periksa kapasitas penyimpanan sebelum build besar atau mengunduh file besar. Jika ruang kosong kurang dari 10 GB, hentikan proses besar dan laporkan; jangan menghapus cache untuk mengosongkan ruang tanpa izin.
- Hindari membuat salinan, file sementara, backup, dan output build yang tidak diperlukan.
- Praktik ini mengurangi risiko, tetapi tidak dapat menjamin SSD tidak akan mengalami kerusakan.

## 3. Aturan Terminal dan Perbaikan Error
- Sebelum menjalankan perintah, periksa direktori kerja dan pahami dampaknya.
- Jangan menjalankan beberapa proses Gradle/build secara bersamaan.
- Hindari `flutter clean` kecuali ada alasan teknis yang jelas.
- Jangan mengunduh ulang dependency jika cache yang ada masih dapat digunakan.
- Jangan mengulang build jika kode dan konfigurasi tidak berubah.
- Jangan langsung reset, reinstall, atau membersihkan cache ketika terjadi error.
- Baca pesan error sebenarnya, cari penyebab, lalu lakukan perubahan sekecil mungkin.
- Jangan mengulang perintah gagal yang sama tanpa perubahan atau alasan baru.
- Jangan memperbarui Flutter, Gradle, Java, Kotlin, atau Android Gradle Plugin secara otomatis.

## 4. Git dan Backup
- Gunakan Git jika tersedia.
- Jangan melakukan commit atau push otomatis.
- Jangan melakukan force push, hard reset, atau menghapus branch.
- Jangan menimpa pekerjaan pengguna.
- Buat checkpoint/backup sebelum perubahan besar jika sesuai, tanpa membuat salinan berlebihan.
- Pastikan `.gitignore` mengecualikan file rahasia, file lokal, dan artefak build yang tidak perlu.

## 5. Standar Pengembangan
- Gunakan struktur feature-based yang konsisten.
- Pisahkan UI, model, service, dan utilitas sesuai kebutuhan.
- Gunakan nama class, file, dan variabel yang jelas.
- Hindari duplikasi kode dan dependency yang tidak diperlukan.
- Tulis kode yang mudah dibaca dan dipelihara.
- Tangani loading, empty state, error, dan pembatalan proses.
- Jangan membuat tombol atau fitur palsu yang seolah-olah berhasil.
- Jangan mengubah arsitektur besar tanpa alasan teknis dan penjelasan.

## 6. Aturan UI/UX
- Gunakan Material Design 3.
- Desain harus premium, modern, minimalis, konsisten, dan nyaman di Android.
- Perhatikan ukuran layar, safe area, scrolling, dan overflow.
- Gunakan komponen, warna, tipografi, radius, dan spacing secara konsisten.
- Jangan mengubah identitas visual tanpa alasan dan persetujuan.

## 7. Sistem Tema
- Sediakan Dark Mode, Light Mode, dan System Default.
- Tema awal adalah Dark Mode.
- Simpan preferensi tema secara lokal.
- Perubahan tema diterapkan langsung tanpa restart.
- Semua halaman harus mengikuti tema aktif.
- Light Mode harus dirancang dengan baik, bukan sekadar membalik warna Dark Mode.

## 8. Privasi dan Keamanan
- Jangan mengunggah gambar atau dokumen tanpa persetujuan pengguna.
- Beri tahu pengguna jika file akan dikirim ke layanan pihak ketiga.
- Jangan mengklaim fitur berjalan offline jika membutuhkan internet.
- Minimalkan penyimpanan file sementara dan data pribadi.
- Jangan menyimpan isi dokumen/gambar ke riwayat jika tidak diperlukan.
- Jangan menanamkan API key rahasia langsung di source code, APK, atau repository.
- Jangan pernah menampilkan atau mengirimkan token/credential pengguna dalam laporan.

## 9. Dependency dan API
- Utamakan package gratis dan kompatibel dengan versi Flutter proyek.
- Periksa dokumentasi, pemeliharaan package, lisensi, dan kompatibilitas sebelum memilih.
- Jangan menambahkan dependency hanya untuk kebutuhan yang sebenarnya dapat ditangani kode yang ada.
- Verifikasi harga, kuota, dan batas free tier API dari dokumentasi terbaru sebelum integrasi.
- Jangan mengasumsikan layanan gratis selamanya.
- Untuk prototipe, jelaskan risiko pengelolaan API key. Untuk aplikasi publik, rekomendasikan backend proxy yang aman.

## 10. Pengujian
- Jalankan pemeriksaan yang relevan setelah perubahan.
- Uji alur normal, input tidak valid, pembatalan, dan kegagalan.
- Jangan menyatakan fitur berhasil jika belum diuji.
- Laporkan error yang belum terselesaikan secara jujur.

## 11. Aturan Phase
- Baca aturan ini, `docs/BLUEPRINT.md`, `docs/ROADMAP.md`, dan prompt phase aktif sebelum mulai.
- Kerjakan hanya ruang lingkup phase aktif.
- Pertahankan fitur yang telah selesai pada phase sebelumnya.
- Jangan melanjutkan phase berikutnya tanpa instruksi pengguna.
- Jika ada keputusan penting atau perubahan ruang lingkup, jelaskan dan minta persetujuan.
- Setelah selesai, berikan laporan file yang dibuat/diubah, fitur, pengujian, dan kendala.
- Tunggu instruksi pengguna sebelum melanjutkan.

## 12. Pelaporan
Setiap laporan harus ringkas tetapi jelas, meliputi:
1. Ringkasan pekerjaan.
2. File yang dibuat atau diubah.
3. Dependency atau konfigurasi yang berubah.
4. Pengujian yang dilakukan dan hasilnya.
5. Kendala atau keterbatasan.
6. Langkah berikutnya yang menunggu persetujuan.

EFISIENSI TOKEN & KOMUNIKASI

### A. Jawaban Singkat
- Gunakan bahasa Indonesia yang singkat, jelas, dan langsung ke inti.
- Hindari penjelasan panjang, basa-basi, dan pengulangan informasi.
- Jangan menjelaskan setiap langkah secara detail kecuali diminta.
- Jangan memberikan teori atau tutorial yang tidak diperlukan.
- Utamakan hasil pekerjaan daripada penjelasan.

### B. Laporan Pekerjaan
Setiap selesai mengerjakan tugas, gunakan format:

**Status:** Berhasil / Gagal / Sebagian

**Perubahan:**
- Sebutkan file yang dibuat atau diubah.
- Jelaskan perubahan secara singkat.

**Pengujian:**
- Sebutkan hasil pengujian.
- Tampilkan error hanya jika ada.

**Catatan:** Hanya tampilkan jika ada hal penting.

Maksimal 5 poin utama dalam laporan, kecuali diperlukan informasi tambahan.

### C. Penghematan Token
- Hindari mengulang isi BLUEPRINT.md, ROADMAP.md, dan aturan.md.
- Jangan menampilkan ulang seluruh kode yang sudah dibuat.
- Jangan memberikan rangkuman panjang setiap selesai bekerja.
- Jangan melakukan analisis berulang terhadap hal yang sudah dipastikan.
- Jangan mencari informasi eksternal jika tidak diperlukan.
- Jangan membuat dokumentasi tambahan tanpa diminta.
- Jangan menghasilkan beberapa alternatif solusi jika satu solusi sudah cukup.

### D. Cara Bekerja
- Baca hanya file yang relevan dengan tugas saat ini.
- Kerjakan tugas sesuai phase yang sedang berjalan.
- Fokus pada perubahan yang diminta.
- Jangan mengerjakan fitur phase berikutnya lebih awal.
- Jika tidak ada masalah, langsung lanjutkan pekerjaan.
- Jika menemukan masalah penting, jelaskan secara singkat sebelum mengambil keputusan.

### E. Penggunaan Token
Prioritaskan penggunaan token untuk:
1. Analisis kode yang diperlukan.
2. Implementasi fitur.
3. Perbaikan bug.
4. Pengujian aplikasi.

Jangan menghabiskan token untuk penjelasan yang tidak berhubungan langsung dengan pekerjaan.

### F. Batasan Penting
- Jangan mengurangi kualitas kode demi menghemat token.
- Jangan melewatkan pengujian penting.
- Jangan menyembunyikan error atau masalah.
- Jangan mengubah fitur yang tidak berkaitan.
- Tetap patuhi seluruh aturan keamanan dan batasan proyek yang sudah ditetapkan.

**PRINSIP UTAMA: KERJA MAKSIMAL, PENJELASAN MINIMAL, TOKEN SEEFISIEN MUNGKIN.**
