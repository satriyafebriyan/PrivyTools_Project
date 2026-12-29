# PrivyTools Word-to-PDF Server (All-in-One: Gotenberg + Secure ConvertAPI Proxy)

Folder ini berisi **1 Dockerfile terpadu (`server/Dockerfile`)** yang menggabungkan:
- **Gotenberg 8 + LibreOffice + Font Metrik MS Word** (*Carlito, Caladea, Liberation, DejaVu, Noto*) dengan **Chromium dinonaktifkan** agar hemat RAM.
- **Secure Proxy (`server/proxy/server.mjs`)**:
  - Menyimpan `CONVERTAPI_TOKEN` **hanya di server** (tidak pernah masuk ke APK).
  - Menegakkan batas **3×/hari per IP & per Device ID** (anti-bypass & anti race-condition) + **batas harian global (25×/hari)**.
  - Antrean Gotenberg **`concurrency = 1`** + rate limit per menit + validasi `word/document.xml` + batas upload **8 MB** agar stabil di RAM 512 MB.

---

## Cara Deploy Gratis di Render.com (5 Langkah)
1. Push proyek ini ke **GitHub** (tenang, `env.local.json` dan `server/.env` sudah diblokir `.gitignore`).
2. Buka [render.com](https://render.com) → **New +** → **Web Service** → pilih repo GitHub Anda.
3. Atur konfigurasi berikut:
   - **Root Directory:** `server` *(penting agar Render hanya membangun folder `server/`, bukan proyek Flutter)*
   - **Language / Runtime:** `Docker`
   - **Instance Type:** `Free` (512 MB RAM) atau lebih tinggi jika butuh dokumen > 8 MB.
4. Tambahkan **Environment Variables** di Render:
   - `CONVERTAPI_TOKEN` = *(token ConvertAPI baru milik Anda)*
   - `PROXY_APP_KEY` = *(teks acak rahasia pilihan Anda)*
   - *(Opsional agar kuota tidak reset saat Render sleep)* `UPSTASH_REDIS_REST_URL` & `UPSTASH_REDIS_REST_TOKEN` dari akun gratis Upstash Redis.
5. Klik **Create Web Service**. Setelah selesai (~3–5 menit), Anda akan mendapat URL HTTPS, misalnya:
   `https://privytools-pdf.onrender.com`
   Uji dengan membuka `https://privytools-pdf.onrender.com/health`.

---

## Cara Menghubungkan ke Flutter (`env.local.json`)
Isi `env.local.json` di root proyek (**JANGAN masukkan `CONVERTAPI_TOKEN` saat build APK rilis!**):
```json
{
  "WORD_TO_PDF_PROXY_URL": "https://privytools-pdf.onrender.com",
  "WORD_TO_PDF_PROXY_KEY": "SAMA_DENGAN_PROXY_APP_KEY_DI_RENDER"
}
```
Jalankan di HP Anda:
```bash
flutter run --dart-define-from-file=env.local.json
```
