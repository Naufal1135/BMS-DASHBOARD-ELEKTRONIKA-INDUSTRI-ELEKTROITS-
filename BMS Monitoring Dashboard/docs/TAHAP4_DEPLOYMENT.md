# Tahap 4 — Deployment HTTPS dan uji lewat internet

Dashboard di `dashboard/` dibangun di laptop, lalu folder `dist/` diunggah ke
**Cloudflare Pages** (direct upload, tanpa Git). Data tetap dilindungi oleh login
Supabase + RLS. Website hanya membawa dua nilai publik.

| Item | Nilai |
| --- | --- |
| URL publik | **<https://elin-bms-dashboard.pages.dev>** |
| Proyek Pages | `elin-bms-dashboard`, production branch `main` |
| Alat deploy | `npx wrangler@4.166.0` (tanpa instalasi global, tidak masuk `package.json`) |
| Yang diunggah | Hanya isi `dashboard/dist/` |

## 1. Pilihan hosting

| Hosting | HTTPS & tanpa Git | Variabel `VITE_*` | Batas gratis (dicek Desember 2026) |
| --- | --- | --- | --- |
| **Cloudflare Pages** ✔ | HTTPS otomatis di `*.pages.dev`, `wrangler pages deploy dist` | Build lokal dari `.env.local`, header lewat `_headers` | 20.000 file, 25 MiB per file, request statis tanpa batas |
| Netlify CLI | HTTPS otomatis, `netlify deploy --dir dist` | Build lokal atau *Environment variables* situs | 300 kredit/bulan, 15 kredit per deploy produksi |
| Vercel CLI | HTTPS otomatis, perlu `vercel build` + `--prebuilt` | Pengaturan proyek atau `vercel pull` | Hobby hanya non-komersial, penyimpanan deployment 10 GB |

Alasan memilih Cloudflare Pages: yang diunggah hanya `dist/`, HTTPS dan pengalihan
dari `http://` berjalan otomatis, dan aturan cache cukup ditulis di satu file
`_headers` tanpa rahasia. Paket gratisnya tidak menghitung kuota per deploy dan tidak
membatasi penggunaan non-komersial.

Sumber: [Pages limits](https://developers.cloudflare.com/pages/platform/limits),
[Direct Upload](https://developers.cloudflare.com/pages/platform/direct-upload/),
[Netlify credits](https://docs.netlify.com/manage/accounts-and-billing/billing/billing-for-credit-based-plans/credit-based-pricing-plans/),
[Vercel Hobby](https://vercel.com/docs/plans/hobby).

## 2. Variabel yang dipakai

| Variabel | Isi | Rahasia? |
| --- | --- | --- |
| `VITE_SUPABASE_URL` | Project URL `https://<ref>.supabase.co` | Tidak, memang terkirim ke browser |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | `sb_publishable_...` | Tidak, memang terkirim ke browser |

- **Deploy lewat CLI (cara sekarang):** Vite membaca kedua variabel dari
  `dashboard/.env.local` saat `npm run build` di laptop, lalu menanamkannya ke bundle JS.
  Cloudflare tidak menerima variabel apa pun. Yang diterima hanya file hasil build.
- **Bila kelak build dilakukan di server hosting** (Git integration), isi kedua variabel
  di *Workers & Pages → proyek → Settings → Variables and Secrets* sebagai variabel
  build, lalu deploy ulang. Proyek Direct Upload tidak bisa diubah menjadi proyek Git.
  Untuk itu buat proyek Pages baru.
- **Jangan pernah** memasukkan `sb_secret_...` / `service_role` ke `.env.local`,
  pengaturan hosting, atau file di `dashboard/`. Secret key hanya ada di Node-RED.

## 3. File konfigurasi

| File | Fungsi |
| --- | --- |
| `dashboard/public/_headers` | Disalin ke `dist/_headers`. `/` dan `/index.html` diberi `Cache-Control: no-cache`; `/assets/*` (nama ber-hash) diberi `public, max-age=31536000, immutable` |
| `dashboard/scripts/Cek-Rahasia.ps1` | Memeriksa `dist/` (atau salinan unduhan) tanpa mencetak nilai: tidak ada nilai `sb_secret_…`/JWT, tepat satu `sb_publishable_` yang sama dengan `.env.local`, satu URL Supabase, dan tidak ada nilai dari `uji-akses.local.env`. Keluar dengan kode 1 bila gagal |
| `dashboard/package.json` | Script `cek-dist` dan `deploy` (build → cek rahasia → `wrangler pages deploy … --force`). Tidak ada dependency baru |
| `dashboard/.gitignore` | Menambahkan `.wrangler` (cache lokal wrangler) |

`_headers` tidak memakai pola `/*` untuk `Cache-Control` karena Pages menggabungkan
header dari semua aturan yang cocok.

## 4. Deploy pertama (sekali saja)

Butuh akun Cloudflare (dibuat sendiri di <https://dash.cloudflare.com/sign-up>).

1. Login CLI (browser terbuka, Anda login dan klik **Allow**):

   ```powershell
   Set-Location -LiteralPath 'D:\ELIN BMS Integrated\dashboard'
   npx --yes wrangler@4.166.0 login
   npx --yes wrangler@4.166.0 whoami
   ```

   Token OAuth tersimpan di profil Windows
   (`%APPDATA%\xdg.config\.wrangler\config\default.toml`), bukan di folder proyek.
2. Buat proyek Pages **dengan `--force`** (sudah dilakukan 8 Desember 2026):

   ```powershell
   npx --yes wrangler@4.166.0 pages project create elin-bms-dashboard --production-branch main --force
   ```

3. Deploy: `npm run deploy`.

> **Mengapa `--force`.** Sejak 2026, wrangler mengalihkan `pages project create` /
> `pages deploy` untuk proyek statis baru ke **Cloudflare Workers** bila dijalankan oleh
> agen AI. Perintah yang dijalankan manusia langsung tidak dialihkan. Alur *Create
> application → Upload* di dasbor juga membuat Worker. Pada percobaan pertama, pengalihan
> ini menambah devDependency `wrangler` dan `@cloudflare/vite-plugin`, menimpa script
> `deploy`/`preview`, mengubah `vite.config.ts`, membuat `wrangler.jsonc`, mendaftarkan
> subdomain `bms-dashboard.workers.dev`, lalu deploy tanpa pemeriksaan rahasia. Semua
> perubahan file sudah dikembalikan. Situs `*.workers.dev` juga **tidak mengalihkan**
> `http://` ke `https://`, sedangkan `*.pages.dev` mengalihkannya.
> `--force` membuat proyek Pages asli. Script `deploy` tetap memakai `--force` sebagai
> pengaman. Jika keluaran deploy menyebut *"Delegating to … Workers"* atau
> URL-nya `*.workers.dev`, hentikan. Periksa apakah `package.json` atau `vite.config.ts`
> berubah dan apakah muncul `wrangler.jsonc`. Folder ini tidak memakai Git, jadi simpan
> salinan file tersebut sebelum deploy bila ragu.

Dua Worker yang terlanjur terbuat (`elin-bms-dashboard` dan `summer-cake-8b46` di
`bms-dashboard.workers.dev`) **sudah dihapus** pada 8 Desember 2026 dengan
`npx --yes wrangler@4.166.0 delete <nama>`. Keduanya sekarang mengembalikan 404.
Subdomain akun `bms-dashboard.workers.dev` masih terdaftar, tetapi tidak menyajikan apa pun.

## 5. Deploy ulang

```powershell
Set-Location -LiteralPath 'D:\ELIN BMS Integrated\dashboard'
npm test
npm run deploy      # = npm run build → npm run cek-dist → wrangler pages deploy dist
```

Bila `cek-dist` mencetak `HASIL: GAGAL`, upload tidak dijalankan. Setelah deploy,
`index.html` tidak di-cache, jadi pengguna mendapat versi baru pada pemuatan berikutnya.
Deployment lama tetap ada di *Workers & Pages → elin-bms-dashboard → Deployments*.
Pilih **Rollback** bila versi baru bermasalah.

## 6. Uji setelah deploy

Jalankan dari `dashboard/`. Tidak ada perintah yang mencetak key.

```powershell
$url = 'https://elin-bms-dashboard.pages.dev'
# a. HTTPS 200 + header cache; http:// dialihkan ke https://
curl.exe -sI "$url/"
curl.exe -sI "http://$(([uri]$url).Host)/"
curl.exe -sI "$url/assets/<nama-file>.js"

# b. Unduh index.html + aset dari URL publik ke folder sementara, lalu periksa
$tmp = Join-Path $env:TEMP 'bms-dist-publik'; New-Item -ItemType Directory -Force $tmp | Out-Null
curl.exe -s "$url/" -o "$tmp\index.html"
Select-String -Path "$tmp\index.html" -Pattern '/assets/[^"]+' -AllMatches |
  ForEach-Object { $_.Matches.Value } | Sort-Object -Unique |
  ForEach-Object { curl.exe -s "$url$_" -o (Join-Path $tmp (Split-Path $_ -Leaf)) }
.\scripts\Cek-Rahasia.ps1 -Target $tmp

# c. Data API tanpa login, hanya publishable key (key dibaca dari .env.local, tidak dicetak)
#    Header ditulis ke file sementara agar key tidak muncul di layar maupun di argumen curl.
$e = @{}; Get-Content .env.local | Where-Object { $_ -match '^\s*VITE_' } |
  ForEach-Object { $k, $v = $_ -split '=', 2; $e[$k.Trim()] = $v.Trim().Trim('"') }
$hf = Join-Path $env:TEMP 'bms-h.txt'
"apikey: $($e.VITE_SUPABASE_PUBLISHABLE_KEY)`nAuthorization: Bearer $($e.VITE_SUPABASE_PUBLISHABLE_KEY)" |
  Set-Content -Encoding ascii $hf
curl.exe -s -H "@$hf" -w "`nHTTP %{http_code}`n" "$($e.VITE_SUPABASE_URL)/rest/v1/battery_readings?select=sample_id&limit=1"
Remove-Item $hf -Force

# d. 14 skenario akses lewat Data API
npm run uji-akses
```

| Uji | Harus |
| --- | --- |
| a | `HTTP/1.1 200` (atau `HTTP/2 200`) untuk `https://`. `http://` memberi `301/308` dengan `Location: https://…`. `Cache-Control: no-cache` untuk `/`, `max-age=31536000, immutable` untuk aset |
| b | `HASIL: semua pemeriksaan rahasia lulus.` |
| c | `401` dengan kode `42501` (*permission denied*) atau `[]`. Tidak boleh ada `sample_id` |
| d | `Semua 14 skenario LULUS.` |

Hasil nyata deploy pertama: lihat bagian 11.

## 7. Checklist uji HP lewat data seluler

**Sebelumnya, di Supabase (Anda yang melakukan):** *Authentication → URL Configuration*,
lalu set **Site URL** = `https://elin-bms-dashboard.pages.dev` dan tambahkan `https://elin-bms-dashboard.pages.dev/**` ke **Redirect URLs**.
Login password tidak memakai redirect, tetapi tautan email (reset password,
undangan) akan mengarah ke Site URL. Pendaftaran publik tetap mati.

Matikan **Wi-Fi HP**, nyalakan data seluler, pastikan ESP32 sedang mengirim.

| # | Langkah | Hasil yang diharapkan | ✔ |
| --- | --- | --- | --- |
| 1 | Buka `https://elin-bms-dashboard.pages.dev` | Gembok HTTPS, hanya form login, tidak ada angka | |
| 2 | Login akun pertama | Perangkat `bms-01` terpilih otomatis (dashboard memilih perangkat dengan sampel terbaru; bila `bms-test` yang terpilih, berarti ESP32 belum mengirim). Tampil SOC, Tegangan pack, Arus (+ Pengisian / − Pelepasan), Suhu MOS; waktu sampel terakhir dalam zona waktu HP; badge **Data terbaru** | |
| 3 | Lihat grafik | Grafik SOC dan tegangan 1 jam terakhir; tabel data di bawahnya | |
| 4 | Diam 30 detik tanpa menyentuh layar | Waktu sampel terakhir maju sekitar tiap 10 detik tanpa reload. Grafik bertambah titik dalam ≤ 30 detik | |
| 5 | Putar HP ke potret/lanskap, geser ke kanan | Metrik 2×2, grafik bertumpuk, **tidak ada scroll horizontal** | |
| 6 | Logout | Kembali ke form login. Angka dan grafik hilang. Tombol *Back* tidak menampilkan data lama | |
| 7 | Buka tab privat/incognito → `https://elin-bms-dashboard.pages.dev` | Hanya form login (sesi tidak terbawa) | |
| 8 | Di tab privat, login akun kedua | "Belum ada data — Akun ini belum diberi akses ke perangkat mana pun." Tidak ada angka | |
| 9 | Logout akun kedua, tutup tab privat | — | |

Jika butir 2 menampilkan **Data belum diperbarui** padahal ESP32 mengirim, cek jam HP
(harus otomatis/sinkron jaringan) dan bandingkan dengan tabel SQL di bagian 8.

## 8. Prosedur uji restart

### Keadaan autostart (diperbarui 8 Desember 2026)

| Komponen | Cara jalan | Menyala sendiri setelah host restart? |
| --- | --- | --- |
| Layanan Windows `mosquitto` | Service otomatis, konfigurasi bawaan, port 1883 | Ya, tetapi **ini bukan broker proyek** (dibiarkan) |
| Broker proyek (TLS 8884, loopback + IP LAN) | Scheduled Task `\ELIN BMS\Mosquitto 8884` (SYSTEM, *At startup*) | **Ya**, setelah `docs/autostart/Pasang-Autostart.ps1` dijalankan |
| Node-RED BMS (editor 127.0.0.1:1881) | Scheduled Task `\ELIN BMS\Node-RED 1881` (SYSTEM, *At startup*). Rahasia dari `C:\ProgramData\ELIN-BMS\nodered-env.bin` | **Ya**, setelah `Pasang-Autostart.ps1` dijalankan |
| ESP32 | Firmware langsung jalan saat diberi daya | Ya |

Cara memasang, rancangan, dan risikonya ada di `docs/TAHAP2_MQTT_NODE_RED.md` (bagian
*Autostart setelah host restart*) dan `docs/autostart/README.md`. Skrip pemasangan sudah
tersedia, tetapi task baru ada setelah pemilik proyek menjalankannya dari PowerShell
administrator. Selama itu belum dilakukan, gunakan jalur manual pada tabel A (langkah 5m–6m).

Cek kapan saja: `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Status`. Status task hanya
terlihat lengkap dari PowerShell administrator.

### Kueri bantu (Supabase SQL Editor)

```sql
-- Q1: 15 sampel terakhir bms-01 dan jeda kirim
select sample_id, measured_at, received_at,
       round(extract(epoch from received_at - measured_at)::numeric, 1) as tunda_s
from public.battery_readings
where device_id = 'bms-01'
order by measured_at desc
limit 15;

-- Q2: jumlah sampel per menit pada 20 menit terakhir (normal ≈ 6)
select date_trunc('minute', measured_at) as menit, count(*) as sampel
from public.battery_readings
where device_id = 'bms-01' and measured_at > now() - interval '20 minutes'
group by 1 order by 1;

-- Q3: sesi boot ESP32 (bagian sample_id sebelum '-') dalam 24 jam terakhir
select split_part(sample_id, '-', 1) as sesi,
       count(*) as sampel, min(measured_at) as mulai, max(measured_at) as akhir
from public.battery_readings
where device_id = 'bms-01' and measured_at > now() - interval '24 hours'
group by 1 order by mulai;
```

Format `sample_id` yang teramati pada 8 Desember 2026: `<ID sesi 16 hex>-<nomor urut>`,
mis. `a5c903fd72153d39-1813`. Nomor urut naik lebih dari 1 per sampel (±8–9). Kemungkinan
penghitungnya bertambah per frame BMS, bukan per publikasi (belum diperiksa di firmware).
Itu tidak masalah selama ID tidak berulang.

### A. Restart host MQTT/Node-RED

| # | Langkah | Perintah / tempat | Hasil yang diharapkan |
| --- | --- | --- | --- |
| 1 | Catat keadaan awal | Q1. Dashboard di HP/laptop lain | Sampel tiap ±10 s, badge **Data terbaru**. Catat `sample_id` & waktu terakhir |
| 2 | Restart Windows host | Start → Restart | — |
| 3 | Selama host mati (> 30 s) | Dashboard di perangkat lain | Badge **Data belum diperbarui**. Waktu sampel terakhir = waktu terakhir di langkah 1, umurnya terus bertambah. Tidak ada angka baru |
| 4 | Setelah host menyala, login, lalu cek layanan **tanpa menjalankan apa pun**. Task sudah jalan sebelum login | `Set-Location -LiteralPath 'D:\ELIN BMS Integrated'; Get-NetTCPConnection -State Listen -LocalPort 8884,1881 -ErrorAction SilentlyContinue \| Select-Object LocalAddress,LocalPort,OwningProcess` | Port 8884 Listen di 127.0.0.1 **dan** IP LAN, port 1881 Listen di 127.0.0.1. Node-RED butuh ±10–30 s setelah boot. Bila kosong setelah 5 menit: lihat langkah 5–6 dan bagian 10 |
| 5 | Cek log broker | `Get-Content -LiteralPath mqtt/.local/broker-autostart.err.log -Tail 20` | `Opening ipv4 listen socket on port 8884` (dua kali: loopback & IP LAN). Dalam ≤ 1 menit: `New client connected … as bms-01` dan klien Node-RED. Bila IP LAN terlambat, `broker-autostart.launcher.log` berisi `Menunggu IP … tersedia` |
| 6 | Cek log Node-RED | `Get-Content -LiteralPath nodered/.local/node-red-autostart.out.log -Tail 30` | `Started flows`, node MQTT terhubung ke `127.0.0.1:8884`, ada HTTP 201 untuk `bms-01`. Opsional: buka editor 127.0.0.1:1881, node **Telemetri v1** berstatus *connected* |
| 5m | *Hanya bila autostart belum dipasang:* jalankan broker manual | Terminal 1: `Set-Location -LiteralPath 'D:\ELIN BMS Integrated'; & 'C:\Program Files\mosquitto\mosquitto.exe' -c mqtt/.local/mosquitto-lan.conf -v` | Seperti langkah 5, di layar terminal |
| 6m | *Hanya bila autostart belum dipasang:* jalankan Node-RED manual | Terminal 2: blok perintah di `TAHAP2_MQTT_NODE_RED.md` (Terminal 2), ditambah `$env:BMS_MQTT_PORT = '8884'` sebelum `node-red …` | Seperti langkah 6, di layar terminal |
| 7 | Cek koneksi | `Get-NetTCPConnection -LocalPort 8884 -State Established` | Ada koneksi dari IP ESP32 dan dari Node-RED (127.0.0.1) |
| 8 | Dashboard | HP / browser | Dalam ≤ 10 s setelah sampel pertama masuk: badge **Data terbaru**. Grafik menampilkan celah (garis putus) sepanjang waktu host mati |
| 9 | Kueri | Q1, Q2, Q3 | Sampel baru memakai ID sesi yang **sama** (ESP32 tidak restart) dengan nomor urut yang terus naik. Q2 kembali ±6/menit. Menit saat host mati kosong. `tunda_s` kembali kecil (< 2 s) |

Catatan `BMS_MQTT_PORT`: `nodered/settings.cjs` memakai 8883 sebagai default, sedangkan
broker proyek mendengarkan di 8884. Task autostart sudah mengisi `BMS_MQTT_PORT=8884`.
Untuk jalur manual (6m), isi variabel ini sendiri.

Uji juga pemulihan proses tanpa restart host. Dari Task Manager, matikan `mosquitto.exe`
milik SYSTEM. Peluncur harus menyalakannya lagi dalam ±10–20 s, dan
`broker-autostart.launcher.log` mencatat `berhenti, kode keluar …` lalu `mulai, PID …`.

### B. Restart ESP32

| # | Langkah | Perintah / tempat | Hasil yang diharapkan |
| --- | --- | --- | --- |
| 1 | Catat keadaan awal | Q1 | Catat `sample_id` terakhir (bagian ID sesi + nomor urut) |
| 2 | Tekan tombol **EN/RST**, atau cabut-pasang daya | ESP32 | — |
| 3 | Pantau broker | `Get-Content -LiteralPath mqtt/.local/broker-autostart.err.log -Tail 5 -Wait` (atau Terminal 1 bila broker manual) | `Client bms-01 … disconnected` lalu `New client connected … as bms-01` |
| 4 | Pantau serial (opsional, USB) | Serial Monitor 115200 | Boot → Wi-Fi tersambung → NTP tersinkron → MQTT tersambung → pembacaan BMS muncul |
| 5 | Dashboard selama jeda | HP | Bila jeda > 30 s: **Data belum diperbarui** dengan waktu sampel terakhir sebelum restart |
| 6 | Setelah pulih | HP | **Data terbaru**, waktu sampel maju tiap ±10 s |
| 7 | Cek ID sesi | Q1, Q3 | `sample_id` setelah restart memakai **ID sesi baru** (16 karakter hex sebelum `-`, berbeda dari langkah 1). Q3 menampilkan dua sesi yang rentang waktunya tidak tumpang tindih. Nomor urut boleh mulai dari awal. Jumlah baris bertambah ±6/menit (Q2) |
| 8 | Cek tabrakan | Q2 + log Node-RED | Tabrakan ID tidak memunculkan galat, karena Supabase mengabaikan duplikat diam-diam. Tandanya: Node-RED mencatat HTTP 201 tetapi Q2 tidak bertambah, atau Q1 tetap menampilkan `measured_at` lama. Hasil yang diharapkan: tidak ada gejala tersebut |

### Autostart yang dipakai

Rencana pada versi sebelumnya (NSSM atau service yang diarahkan ke path absolut) diganti
dengan dua Scheduled Task bawaan Windows. Alasannya:

- Tidak perlu memasang alat tambahan.
- `mosquitto-lan.conf` tetap memakai path relatif, karena folder kerja task adalah folder proyek.
- Rahasia Node-RED disimpan terenkripsi di `C:\ProgramData\ELIN-BMS`, yang hanya bisa dibuka
  SYSTEM dan Administrators.

Kelola dengan `docs/autostart/Kelola-Autostart.ps1`:

| Aksi | Kegunaan |
| --- | --- |
| `-Aksi Status` | Melihat status task, port, dan log |
| `-Aksi Henti` | Menghentikan task, mis. sebelum menjalankan manual |
| `-Aksi Mulai` | Menyalakan task |
| `-Aksi MulaiUlang` | Menerapkan perubahan konfigurasi |
| `-Aksi Copot` | Kembali ke cara manual |

Uji A di atas adalah uji penerimaan: langkah 4 harus langsung menunjukkan port 8884 dan
1881 aktif tanpa start manual.

Hasil restart pertama (8 Desember 2026, boot 00.41). Node-RED aktif sendiri, tetapi broker
gagal dengan `Unable to open pwfile` (kode 13) karena ACL file `passwords`. Setelah SYSTEM
diberi izin baca (lihat bagian 10), broker naik sendiri pada 00.47.30. Port 8884 aktif di
127.0.0.1 dan IP-LAN-BROKER, dan ada koneksi Established dari Node-RED (127.0.0.1) dan
ESP32 (IP-ESP32).

Node-RED lalu tertolak Supabase dengan 401 `Invalid API key`. Penyebabnya, kunci yang
tersimpan adalah versi tersamar dari dashboard (18 karakter). Kunci utuh (41 karakter)
dipasang ulang dengan `Pasang-Autostart.ps1 -KunciDariClipboard`, lalu dicek dengan
`Kelola-Autostart.ps1 -Aksi UjiSupabase` (HTTP 200). Setelah `-Aksi MulaiUlang` pukul
01.18, Node-RED mencatat `accepted … status 201` untuk `bms-01` (01.20.10). Sampel antara
00.47 dan 01.18 ditolak dan tidak dikirim ulang, sehingga grafik menampilkan celah. ID sesi
ESP32 berganti (`ee24959c…` → `ec69f699…`), artinya ESP32 sempat restart selama
rentang tersebut.

Restart kedua (8 Desember 2026, boot 01.25.19). Broker dan Node-RED tidak dijalankan
manual:

| Waktu | Kejadian |
| --- | --- |
| 01.25.36 | Windows tersambung ke Wi-Fi **SSID-LAIN** (IP IP-JARINGAN-LAIN), bukan **SSID-HOTSPOT** (jaringan ESP32) |
| 01.26.04–01.26.12 | Kedua peluncur mulai sebagai SYSTEM. Node-RED Listen di 127.0.0.1:1881 (`Started flows`). Peluncur broker mencatat `Menunggu IP IP-LAN-BROKER tersedia...`, dan Node-RED mencatat `Connection failed` setiap 5 s |
| 01.27.33 | Laptop dipindah ke SSID-HOTSPOT (`netsh wlan connect name=SSID-HOTSPOT`) dan mendapat IP IP-LAN-BROKER lagi. Broker langsung start, Listen di 127.0.0.1:8884 dan IP-LAN-BROKER:8884 |
| 01.27.35 / 01.27.37 | `bms-01` (ESP32, IP-ESP32) dan `node-red-bms` tersambung (TLS) |
| 01.27.4x | Node-RED: `accepted … status 201`. ID sesi ESP32 tetap `ec69f699…` (ESP32 tidak restart), dan nomor urut berlanjut |

Kesimpulan: autostart lulus. Satu-satunya langkah manual disebabkan oleh pilihan jaringan
Wi-Fi. Untuk mencegahnya terulang, profil SSID-LAIN diubah ke *Connect manually*
(`netsh wlan set profileparameter name="SSID-LAIN" connectionmode=manual`), sehingga
setelah boot laptop hanya tersambung otomatis ke SSID-HOTSPOT (urutan profil pertama).
Profil lain yang masih *Connect automatically* bisa menimbulkan hal serupa bila
SSID-HOTSPOT belum terlihat saat boot.

## 9. Catatan retensi data

**Volume.** 1 sampel / 10 s = **8.640 baris/hari/perangkat** ≈ 259.000 baris/bulan.

**Perkiraan ukuran per baris** (`battery_readings`: 2 teks pendek, 2 `timestamptz`,
`smallint` ×2, `double precision` ×3):

| Bagian | Perkiraan |
| --- | --- |
| Baris heap (header 24 B + data ±80 B + pointer) | ±110 B |
| Indeks PK `(device_id, sample_id)` | ±50 B |
| Indeks `(device_id, measured_at DESC)` | ±35 B |
| **Total** | **±150–250 B/baris** |

| Periode | 1 perangkat |
| --- | --- |
| Per hari | ±1,3–2,2 MB |
| Per bulan | **±40–65 MB** |
| Kuota database paket Free Supabase | **500 MB** per proyek ([pricing](https://supabase.com/pricing), [database size](https://supabase.com/docs/guides/platform/database-size)) |
| Perkiraan penuh | ±7–12 bulan tanpa retensi (dikurangi ruang skema sistem Supabase) |

Bila ukuran disk penuh, proyek Free masuk **read-only** dan INSERT dari Node-RED gagal
(`cannot execute INSERT in a read-only transaction`). Proyek Free juga dijeda setelah
±1 minggu tanpa aktivitas, misalnya bila ESP32 dan Node-RED mati lama.

Ukur angka sebenarnya setelah beberapa hari berjalan:

```sql
select count(*) as baris,
       pg_size_pretty(pg_total_relation_size('public.battery_readings')) as total,
       pg_total_relation_size('public.battery_readings') / greatest(count(*), 1) as byte_per_baris,
       pg_size_pretty(pg_database_size(current_database())) as seluruh_db
from public.battery_readings;
```

**Usulan kebijakan** (belum diterapkan, butuh migrasi terpisah):

| Data | Simpan | Cara |
| --- | --- | --- |
| Mentah 10 s | 30 hari (±1,5–2 MB × 30 ≈ 40–65 MB) | Hapus harian `measured_at < now() - interval '30 days'` lewat `pg_cron` |
| Ringkasan 5 menit (avg/min/max) | 1 tahun (±105.000 baris) | Tabel `battery_readings_5m` diisi `pg_cron` sebelum penghapusan. RLS sama dengan tabel mentah |
| Ringkasan harian | Selamanya | Tabel/view materialisasi harian |
| Data dummy `bms-test` | Hapus setelah uji | `supabase/seed/03_bersihkan_dummy.sql` |

Penghapusan memakai role admin/`pg_cron`. Role `service_role` sengaja tidak punya
`DELETE` (Tahap 1).

**Contoh query agregasi** (UTC disimpan; tampilkan per hari WIB):

```sql
-- Riwayat harian (24 jam) per 5 menit: ±288 titik, bukan 8.640
select date_bin('5 minutes', measured_at, timestamptz '2000-01-01') as waktu,
       count(*)                          as sampel,       -- < 30 berarti ada celah
       round(avg(soc_pct), 1)            as soc_avg,
       min(soc_pct)                      as soc_min,
       round(avg(pack_voltage_v)::numeric, 2) as tegangan_avg,
       round(min(pack_voltage_v)::numeric, 2) as tegangan_min,
       round(max(pack_voltage_v)::numeric, 2) as tegangan_max,
       round(avg(pack_current_a)::numeric, 2) as arus_avg,
       round(max(mos_temperature_c)::numeric, 1) as suhu_mos_max
from public.battery_readings
where device_id = 'bms-01' and measured_at >= now() - interval '24 hours'
group by 1 order by 1;

-- Riwayat mingguan per 1 jam: ±168 titik
select date_bin('1 hour', measured_at, timestamptz '2000-01-01') as waktu,
       count(*) as sampel,                                  -- normal 360
       round(avg(soc_pct), 1) as soc_avg,
       round(avg(pack_voltage_v)::numeric, 2) as tegangan_avg,
       round(max(mos_temperature_c)::numeric, 1) as suhu_mos_max
from public.battery_readings
where device_id = 'bms-01' and measured_at >= now() - interval '7 days'
group by 1 order by 1;

-- Ringkasan per hari kalender WIB
select (measured_at at time zone 'Asia/Jakarta')::date as tanggal_wib,
       count(*) as sampel,                                  -- normal 8.640
       min(soc_pct) as soc_min, max(soc_pct) as soc_max,
       round(min(pack_voltage_v)::numeric, 2) as tegangan_min,
       round(max(pack_voltage_v)::numeric, 2) as tegangan_max,
       round(max(mos_temperature_c)::numeric, 1) as suhu_mos_max
from public.battery_readings
where device_id = 'bms-01' and measured_at >= now() - interval '30 days'
group by 1 order by 1;
```

Agar dashboard bisa memakai query ini, buat fungsi RPC atau view
`with (security_invoker = true)` supaya RLS tetap berlaku. Ini pekerjaan lanjutan,
bukan bagian Tahap 4.

**Egress.** Dashboard mengambil riwayat 1 jam penuh (±360 baris) tiap 30 s, sekitar
±80 KB per permintaan sebelum kompresi, atau hingga ±10 MB per jam per tab yang terbuka.
Pantau *Usage → Egress* di Supabase bila dashboard sering dibiarkan terbuka.

## 10. Troubleshooting

| Gejala | Penyebab / tindakan |
| --- | --- |
| Situs menampilkan *Konfigurasi belum lengkap* | `.env.local` kosong/salah saat build. Perbaiki lalu `npm run deploy` |
| `cek-dist` → `GAGAL` | Ada nilai terlarang di `dist/`. Jangan deploy. Periksa `.env.local` (hanya dua variabel `VITE_*`) |
| `wrangler` minta login terus / akun salah | `npx --yes wrangler@4.166.0 logout` lalu `login`, cek `whoami` |
| `Project not found` saat deploy | Jalankan `pages project create` (bagian 4) dengan nama yang sama seperti di script `deploy` |
| Versi lama masih tampil | Cek `curl.exe -sI <URL>/` → harus `Cache-Control: no-cache`. Muat ulang. Di HP tutup lalu buka ulang tab |
| Login gagal di HP tetapi berhasil di laptop | Salah ketik / keyboard HP menambah spasi atau huruf kapital. Akun dibuat admin, pendaftaran publik mati |
| Selalu *Data belum diperbarui* | ESP32/broker/Node-RED mati (bagian 8), atau jam HP meleset. Cek Q1 |
| *Gagal memuat pembaruan* | Sinyal seluler hilang, atau proyek Supabase dijeda/read-only (cek dashboard Supabase) |
| Supabase menolak INSERT `read-only transaction` | Database penuh. Terapkan retensi (bagian 9) |
| Setelah host restart tidak ada data baru | `Kelola-Autostart.ps1 -Aksi Status` (PowerShell administrator). Task belum ada → jalankan `docs/autostart/Pasang-Autostart.ps1`. Task ada tetapi port kosong → baca `*-autostart.launcher.log` dan `*.err.log` di `mqtt/.local` / `nodered/.local` |
| `broker-autostart.err.log`: `Unable to open pwfile "mqtt/.local/passwords"`, kode keluar 13 | SYSTEM tidak boleh membaca file `passwords`, yang dibuat `mosquitto_passwd` khusus untuk pemiliknya. Dari PowerShell akun pemilik: `icacls 'D:\ELIN BMS Integrated\mqtt\.local\passwords' /inheritance:r /grant '*S-1-5-18:(R)'`. Broker naik pada percobaan peluncur berikutnya (≤ 5 menit) |
| `node-red-autostart.out.log`: `write_failed … "status":401` | `SUPABASE_SECRET_KEY` di `nodered-env.bin` salah atau terpotong (teramati 8 Desember 2026: kunci tertempel sebagian). Jalankan ulang `Pasang-Autostart.ps1`, salin kunci dengan tombol Copy, cek panjang yang dicetak (±40), lalu `Kelola-Autostart.ps1 -Aksi MulaiUlang` |
| `broker-autostart.launcher.log`: `Menunggu IP …` terus | Pertama, cek jaringan Wi-Fi: `netsh wlan show interfaces` harus menunjukkan SSID **SSID-HOTSPOT** (jaringan ESP32). Bila laptop tersambung ke jaringan lain (mis. SSID-LAIN), jalankan `netsh wlan connect name=SSID-HOTSPOT`. Broker start begitu IP muncul. Jika SSID sudah benar, berarti IP LAN host berubah (DHCP). Buat reservasi DHCP/IP tetap, atau perbarui `listener` di `mosquitto-lan.conf` dan sertifikat LAN, lalu `-Aksi MulaiUlang` |
| Node-RED jalan tetapi node MQTT gagal login / kredensial hilang | Frasa enkripsi di `nodered-env.bin` berbeda dari yang dipakai saat flow disimpan. Jalankan ulang `Pasang-Autostart.ps1` dengan frasa yang benar, lalu `-Aksi MulaiUlang` |
| Broker/Node-RED manual gagal: port sudah dipakai | Task autostart sedang jalan. `Kelola-Autostart.ps1 -Aksi Henti` dulu |

## 11. Hasil verifikasi (8 Desember 2026, ±00.15 WIB)

Deploy: `npm run deploy` → `✨ Deployment complete!` (`https://76ce2a4f.elin-bms-dashboard.pages.dev`,
alias produksi `https://elin-bms-dashboard.pages.dev`). Bundle `assets/index-CrdjskWN.js`.

| Uji | Perintah | Hasil |
| --- | --- | --- |
| Lokal | `npm ci` / `npm test` / `npm run build` | 0 vulnerabilities / 9 dari 9 lulus / build sukses (JS 615 kB, gzip 187 kB) |
| Lokal | `npm run cek-dist` | Lulus. Tidak ada nilai `sb_secret_…`/JWT, 1 key `sb_publishable_` = `.env.local`, 1 URL Supabase, 0 nilai dari `uji-akses.local.env`. Teks `sb_secret`/`service_role` hanya muncul sebagai kode pengaman (supabase-js dan `src/lib/supabase.ts`) |
| 5a | `curl -I https://elin-bms-dashboard.pages.dev/` | `HTTP/1.1 200 OK`, `Cache-Control: no-cache` |
| 5a | `curl -I http://elin-bms-dashboard.pages.dev/` | `HTTP/1.1 301 Moved Permanently`, `Location: https://elin-bms-dashboard.pages.dev/` |
| 5a | `curl -I …/assets/index-CrdjskWN.js` | `200`, `Cache-Control: public, max-age=31536000, immutable` |
| 5a | `…/_headers` | Tidak tersaji (yang dikembalikan `index.html`) |
| 5b | Unduh `index.html`, JS, CSS, favicon dari URL publik → `Cek-Rahasia.ps1` | Hash keempat file = `dist/`. `HASIL: semua pemeriksaan rahasia lulus.` |
| 5c | `curl` `/rest/v1/battery_readings?select=sample_id&limit=1` dengan publishable key saja | `HTTP 401`, `{"code":"42501", … "permission denied for table battery_readings"}`. `devices` dan `device_access` juga `401`/`42501` |
| 5d | `npm run uji-akses` | `Semua 14 skenario LULUS.` |
| Data | Akun pertama membaca `bms-01` | Sampel terbaru berumur 7 s, interval 10 s, total 216 baris |

Petunjuk (*hint*) PostgREST pada 5c ("GRANT SELECT … TO anon") **tidak boleh** diikuti.
Penolakan itu memang perilaku yang diinginkan.

Belum diuji: checklist HP (bagian 7), prosedur restart (bagian 8), dan setelan Site URL
Supabase. Ketiganya dijalankan oleh pemilik proyek.
