# BLUEPRINT — PRIVYTOOLS

## 1. Identitas Proyek
- Nama aplikasi: PrivyTools
- Platform: Android
- Framework: Flutter
- Bahasa: Dart
- Konsep: All-in-one Image & Document Utility
- Model pemrosesan: Hybrid (Local Processing + Cloud API)
- Prioritas: Free-first, stabil, aman, dan mudah digunakan.

## 2. Deskripsi
PrivyTools menyediakan alat untuk mengolah gambar dan dokumen dalam satu aplikasi Android. Pemrosesan dilakukan secara lokal apabila memungkinkan. Fitur yang membutuhkan AI atau layanan konversi dapat menggunakan Cloud API dengan persetujuan pengguna.

## 3. Fitur Utama

### A. Image Compressor
- Memilih gambar dari perangkat.
- Mengompres gambar berdasarkan target ukuran, misalnya di bawah 2 MB.
- Mengatur kualitas kompresi.
- Menampilkan ukuran dan resolusi sebelum/sesudah.
- Menyimpan hasil ke perangkat.
- Pemrosesan lokal.
- Target ukuran adalah target yang diusahakan, bukan jaminan mutlak.

### B. Image to PDF
- Memilih satu atau beberapa gambar.
- Menampilkan preview dan daftar gambar.
- Mengatur urutan dan menghapus pilihan.
- Menggabungkan gambar menjadi satu PDF.
- Menyimpan dan membagikan hasil jika memungkinkan.
- Pemrosesan lokal.

### C. Background Remover
- Memilih dan menampilkan preview gambar.
- Menghapus background menggunakan AI.
- Menampilkan perbandingan sebelum/sesudah.
- Menyimpan hasil.
- Pilihan background transparan atau warna jika didukung.
- Cloud API dapat digunakan; alternatif lokal boleh dipertimbangkan jika realistis.
- Wajib meminta persetujuan sebelum upload.

### D. Word to PDF
- Memilih dokumen DOCX.
- Memvalidasi file.
- Mengonversi DOCX menjadi PDF.
- Menampilkan status proses.
- Menyimpan, membuka, atau membagikan PDF.
- Pilih solusi lokal atau cloud berdasarkan kelayakan dan kualitas.
- Jelaskan keterbatasan format yang didukung.

## 4. Model Pemrosesan
**Lokal:** Image Compressor dan Image to PDF; fitur lain jika memungkinkan.
**Cloud:** Background Remover atau Word to PDF jika diperlukan.

Jangan mengklaim fitur offline jika sebenarnya membutuhkan internet.

## 5. Struktur Folder Acuan
```text
privytools/
├── aturan.md
├── README.md
├── docs/
│   ├── BLUEPRINT.md
│   └── ROADMAP.md
├── prompts/
│   ├── phase-1.md
│   ├── phase-2.md
│   ├── phase-3.md
│   ├── phase-4.md
│   └── phase-5.md
├── assets/
│   ├── images/
│   ├── icons/
│   └── fonts/
├── lib/
│   ├── main.dart
│   ├── app/
│   ├── core/
│   │   ├── theme/
│   │   ├── constants/
│   │   └── utils/
│   ├── models/
│   ├── features/
│   │   ├── home/
│   │   ├── compressor/
│   │   ├── image_to_pdf/
│   │   ├── background_remover/
│   │   ├── word_to_pdf/
│   │   ├── history/
│   │   └── settings/
│   └── shared/
│       ├── widgets/
│       └── components/
└── test/
```
Struktur ini adalah acuan, bukan alasan untuk memaksakan folder kosong. Sesuaikan secara wajar dengan implementasi.

## 6. UI/UX
- Premium modern, minimalis, profesional.
- Material Design 3.
- Deep navy/dark blue-gray untuk Dark Mode.
- Electric violet sebagai aksen utama dan teal sebagai aksen sekunder.
- Light Mode menggunakan off-white, surface putih, teks navy, aksen violet dan teal.
- Gunakan tipografi, spacing, radius, dan komponen yang konsisten.

## 7. Halaman
- Home: branding, pengantar, kategori Image Tools dan Document Tools.
- Image Compressor.
- Image to PDF.
- Background Remover.
- Word to PDF.
- History.
- Settings.

Bottom navigation: Home, History, Settings. Halaman fitur dibuka dari Home.

Home hero:
- Judul: “Your Files, Your Privacy.”
- Deskripsi: “Everything you need to manage images and documents in one place.”

Label kategori fitur:
- Image Compressor — LOCAL PROCESSING.
- Image to PDF — LOCAL PROCESSING.
- Background Remover — CLOUD / LOCAL sesuai implementasi.
- Word to PDF — CLOUD / LOCAL sesuai implementasi.

## 8. Tema
Pilihan: Dark Mode, Light Mode, System Default.
- Default awal: Dark Mode.
- Simpan preferensi secara lokal.
- Terapkan perubahan tanpa restart.
- Seluruh halaman harus responsif terhadap tema.

## 9. Penyimpanan
- Preferensi tema disimpan lokal.
- Riwayat disimpan lokal.
- File hasil disimpan pada lokasi yang sesuai di perangkat.
- Metadata riwayat tidak menjamin file hasil masih ada; periksa keberadaan file saat dibuka.
- Jangan menyimpan duplikasi file yang tidak diperlukan.

## 10. Kandidat Teknologi
Pilih package setelah memeriksa kompatibilitas dan dokumentasi:
- `go_router`: navigasi.
- `shared_preferences`: preferensi tema.
- `file_picker`: pemilihan file.
- `flutter_image_compress`: kompresi gambar.
- `pdf`: pembuatan PDF.
- `path_provider`: lokasi penyimpanan.
- `dio`: komunikasi HTTP/API.
- `image`: manipulasi gambar bila diperlukan.

Daftar ini bukan kewajiban. Jangan menambahkan semuanya sekaligus.

## 11. Keamanan dan Privasi
- Jangan menyimpan API key rahasia di source code atau APK.
- Jangan mengunggah file tanpa persetujuan.
- Jelaskan pemrosesan cloud dan pihak ketiga.
- Minimalkan file sementara.
- Jangan mengirim riwayat ke server tanpa kebutuhan dan persetujuan.

## 12. Batasan MVP
- Android saja.
- Tidak membutuhkan login.
- Tidak membutuhkan Firebase.
- Tidak membutuhkan backend Laravel.
- Prioritaskan solusi gratis.
- Implementasikan hanya sesuai phase aktif.

## 13. Target Akhir
Aplikasi Android yang memiliki empat fitur utama yang berfungsi, tampilan konsisten, riwayat lokal, serta pemrosesan lokal/cloud yang transparan.
