# Tahap 1 — Supabase dan dashboard dengan data dummy

Tujuan tahap ini: database Supabase dengan akses yang terkunci, dan dashboard yang
menampilkan data dummy `bms-test` hanya untuk akun yang diizinkan. Firmware dan
MQTT belum disentuh.

## File tahap ini

| File | Isi |
| --- | --- |
| `supabase/migrations/20261207000000_bms_dashboard.sql` | Tabel `devices`, `device_access`, `battery_readings`; constraint, FK, indeks, grant, RLS |
| `supabase/seed/01_seed_dummy.sql` | Daftarkan `bms-test` & `bms-01`, beri akses akun pertama, 20 sampel `seed-000…seed-019` |
| `supabase/seed/02_tambah_satu_sampel.sql` | Tambah 1 sampel `manual-<waktu>` untuk uji pembaruan otomatis |
| `supabase/seed/03_bersihkan_dummy.sql` | Hapus sampel dummy `seed-*`, `manual-*`, `test-*` |
| `supabase/tests/uji_akses_rls.sql` | 20 skenario uji grant/RLS/constraint di SQL Editor |
| `dashboard/` | Website React + TypeScript + Vite + Chart.js + supabase-js |
| `dashboard/.env.example` | Template `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY` |
| `dashboard/uji-akses.example.env` | Template akun uji untuk `npm run uji-akses` |
| `dashboard/scripts/uji-akses.mjs` | 14 skenario uji akses lewat Data API sungguhan |

## Aturan akses yang dipasang

| Peran | Dipakai oleh | Hak |
| --- | --- | --- |
| `anon` | Pengunjung tanpa login (publishable key) | Tidak ada grant sama sekali |
| `authenticated` | Dashboard setelah login | `SELECT` saja; RLS membatasi ke perangkat di `device_access` milik akun |
| `service_role` | Node-RED (secret key, Tahap 2) | `SELECT` + `INSERT` `battery_readings`, `SELECT` tabel lain. Tanpa `UPDATE`/`DELETE`, jadi `received_at` awal tidak bisa berubah |
| `postgres` (SQL Editor) | Admin | Kelola akun, perangkat, dan `device_access` |

Constraint penting di `battery_readings`: `schema_version = 1`, `soc_pct` 0–100,
`sample_id` 1–64 karakter `[A-Za-z0-9._:-]`, `measured_at ≥ 2025-01-01` (menolak jam
ESP32 yang belum tersinkron NTP), tegangan 0–150 V, arus ±1000 A, suhu MOS −50…150 °C
(NaN/Infinity ikut tertolak), FK ke `devices`, dan PK `(device_id, sample_id)` untuk
deduplikasi.

## Langkah di akun Supabase Anda

Semua dilakukan di <https://supabase.com/dashboard>. Nama menu bisa sedikit berbeda
mengikuti versi dashboard Supabase.

1. **Buat proyek** (region terdekat, mis. Singapore). Simpan password database di
   pengelola password Anda, bukan di folder proyek.
2. **Matikan pendaftaran publik.** Authentication → Sign In / Providers →
   matikan *Allow new users to sign up*. Akun hanya dibuat oleh admin.
3. **Jalankan migrasi.** SQL Editor → New query → tempel seluruh isi
   `supabase/migrations/20261207000000_bms_dashboard.sql` → Run. Hasil yang
   diharapkan: `Success. No rows returned`.
4. **Buat dua akun uji.** Authentication → Users → Add user → Create new user.
   Centang *Auto Confirm User*. Contoh: akun pertama (diberi akses) dan akun kedua
   (tanpa akses). Salin kolom **UID** keduanya.
5. **Isi seed.** Buka `supabase/seed/01_seed_dummy.sql`, ganti
   `GANTI_DENGAN_UUID_AKUN_PERTAMA` dan `GANTI_DENGAN_UUID_AKUN_KEDUA` dengan dua UID
   tadi, tempel ke SQL Editor → Run. Hasil yang diharapkan: tabel ringkasan berisi
   `bms-01` (1 akun, 0 sampel) dan `bms-test` (1 akun, 20 sampel). Seed aman
   dijalankan ulang; sampel `seed-*` dibuat ulang relatif ke `now()`.
6. **Uji akses di SQL.** Buka `supabase/tests/uji_akses_rls.sql`, ganti dua UUID
   yang sama di bagian `param`, Run. Hasil yang diharapkan: 20 baris dengan kolom
   `lulus = true` semua. Skrip ini tidak mengubah data.
7. **Ambil kunci publik.** Project Settings → API Keys: salin *Project URL* dan
   *Publishable key* (`sb_publishable_...`). Jangan pakai *Secret key* di dashboard.

## Langkah di laptop Anda

Butuh Node.js **20.19+ atau 22.12+** (disarankan 22 LTS), karena Vite 8 mensyaratkannya.
Cek dengan `node -v`.

```powershell
cd "D:\ELIN BMS Integrated\dashboard"
npm install
Copy-Item .env.example .env.local
notepad .env.local          # isi VITE_SUPABASE_URL dan VITE_SUPABASE_PUBLISHABLE_KEY
npm run dev                 # buka http://localhost:5173
```

`.env.local` sudah diabaikan Git. Kalau nilainya kosong, masih placeholder, atau
berisi secret key, website menampilkan layar *Konfigurasi belum lengkap*.

### Uji akses otomatis lewat Data API

```powershell
Copy-Item uji-akses.example.env uji-akses.local.env
notepad uji-akses.local.env     # email & password dua akun uji
npm run uji-akses
```

Hasil yang diharapkan: tabel 14 skenario, semuanya `LULUS`, diakhiri
`Semua 14 skenario LULUS.` Skrip menguji: tanpa login tidak bisa membaca atau menulis;
akun 1 bisa membaca `bms-test` tetapi tidak bisa `INSERT`/`UPDATE`/`DELETE`; akun 2
tidak melihat perangkat, telemetri, atau baris `device_access`.

### Uji manual (kriteria uji Tahap 1)

| # | Langkah | Hasil yang diharapkan |
| --- | --- | --- |
| 1 | Buka dashboard tanpa login | Hanya form login. Tidak ada data. |
| 2 | Login akun pertama | Perangkat `bms-test` terpilih otomatis; SOC 71 %, tegangan, arus (−, *Pelepasan*), Suhu MOS; dua grafik 20 titik; badge **Data terbaru** bila seed baru dijalankan |
| 3 | Tunggu > 30 detik | Badge berubah **Data belum diperbarui**, waktu sampel terakhir tetap terlihat |
| 4 | Jalankan `02_tambah_satu_sampel.sql` di SQL Editor | Dalam ≤ 10 detik, tanpa reload: SOC 66 %, arus +2,15 A *Pengisian*, badge **Data terbaru**, grafik bertambah satu titik |
| 5 | Pilih `bms-01` di pemilih perangkat | Badge **Belum ada data**, metrik "–" |
| 6 | Matikan Wi-Fi laptop sebentar | Dalam ≤ 10 detik muncul **Gagal memuat pembaruan** + nilai & waktu terakhir tetap tampil; hilang sendiri setelah koneksi pulih |
| 7 | Logout | Kembali ke form login; data hilang; tidak ada request lagi (DevTools → Network) |
| 8 | Login akun kedua | "Belum ada data — Akun ini belum diberi akses ke perangkat mana pun." |
| 9 | Jendela privat/incognito | Sama seperti nomor 1 |
| 10 | DevTools → Toggle device toolbar → iPhone 12/14 (390 px), atau buka dari HP di Wi-Fi yang sama dengan `npm run dev -- --host` | Metrik 2×2, grafik bertumpuk, tanpa scroll horizontal |
| 11 | `npm run build` lalu `npm run preview` | Build sukses; hasil di `dist/` berjalan sama seperti mode dev |

Waktu disimpan dalam UTC. Dashboard memformatnya menurut zona waktu browser (ditulis
di baris status, mis. `Asia/Bangkok`).

## Perilaku dashboard

- Nilai terbaru: query `measured_at DESC LIMIT 1` tiap 10 detik. Riwayat: `measured_at ≥ now−1 jam`
  diurutkan naik, tiap 30 detik. Query selalu difilter `device_id` dari daftar
  perangkat yang dikembalikan RLS.
- Umur data dihitung dari `measured_at`. `received_at` hanya ditampilkan sebagai
  keterlambatan kirim ("diterima server +x s setelah diukur").
- Grafik memutus garis bila jarak antar-sampel > 35 detik. Sampel yang terisolasi
  (seperti seed yang berjarak 3 menit) digambar sebagai titik.
- Retry otomatis supabase-js dimatikan untuk polling, dan tiap request dibatasi
  8 detik. Galat langsung terlihat dan polling berikutnya menjadi retry.
- Logout: dashboard dilepas lebih dulu (polling berhenti, request dibatalkan, state
  dibuang), lalu `signOut({ scope: 'local' })` menghapus sesi tersimpan di browser.
- Tabel data 1 jam tersedia di bawah grafik (untuk aksesibilitas dan pengecekan angka).

## Kalau ada masalah

| Gejala | Penyebab umum |
| --- | --- |
| Akun pertama melihat "Akun ini belum diberi akses" | UID di seed salah atau seed belum dijalankan. Cek `select * from device_access;` |
| `permission denied for table ...` di dashboard | Migrasi belum dijalankan, atau grant diubah manual. Jalankan `uji_akses_rls.sql` |
| `Invalid API key` | Publishable key salah atau milik proyek lain |
| Login gagal "Email akun belum dikonfirmasi" | Saat membuat akun, *Auto Confirm User* tidak dicentang |
| Status selalu "Data belum diperbarui" | Wajar untuk data seed setelah 30 detik. Jam laptop yang sangat meleset juga memengaruhi |
