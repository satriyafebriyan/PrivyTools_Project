# Deploy Otomatis PrivyTools Proxy ke Cloudflare Workers (Gratis 100%, Tanpa Kartu)

Jalankan perintah berikut di PowerShell dari folder `server/cloudflare-worker`:

```powershell
cd "D:\Coding AppFile\Flutter 2\privytools\server\cloudflare-worker"

# 1. Login Cloudflare (browser terbuka -> cukup klik Allow 1x)
npx wrangler login

# 2. Buat KV penyimpanan kuota 3x/hari (salin nilai "id" yang muncul, lalu tempel di wrangler.toml)
npx wrangler kv namespace create PRIVYTOOLS_QUOTA

# 3. Simpan token rahasia langsung ke server Cloudflare (tidak pernah masuk Git/APK)
npx wrangler secret put CONVERTAPI_TOKEN
npx wrangler secret put PROXY_APP_KEY

# 4. Deploy (2 detik langsung dapat URL https://privytools-pdf.<nama>.workers.dev)
npx wrangler deploy
```

Setelah deploy, buka `<URL-WORKER>/health` di browser — jika muncul `"status": "ok"`, masukkan URL dan `PROXY_APP_KEY` ke `env.local.json` di root proyek Flutter!
