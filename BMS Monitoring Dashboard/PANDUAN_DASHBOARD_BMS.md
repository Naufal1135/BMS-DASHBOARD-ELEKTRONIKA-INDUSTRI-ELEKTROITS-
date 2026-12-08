# Panduan implementasi dashboard JK BMS

Gunakan dokumen ini bersama `main.cpp` untuk membangun dashboard pemantauan satu baterai. Mulai dengan dashboard dan data dummy, lalu uji jalur MQTT sebelum mengubah firmware. Prompt siap pakai untuk Claude ada di bagian terakhir.

## Arsitektur dan target awal

```text
JK BMS → BLE → ESP32 → MQTT → Mosquitto → Node-RED → HTTPS → Supabase
                                                               ↑
HP / laptop → Dashboard web lewat HTTPS → Supabase Data API ────┘
```

- Perangkat awal adalah JK BMS `JK-BD6A24S10P` dan ESP32 DevKit V1. `main.cpp` membaca JK BMS lewat BLE, mengisi `BatteryStatus`, dan menampilkan hasil di Serial Monitor 115200 baud. Wi-Fi dan MQTT adalah pekerjaan tahap firmware.
- Jalankan Mosquitto dan Node-RED pada host yang selalu menyala di jaringan lokal ESP32. Host tersebut perlu akses keluar ke Supabase lewat HTTPS. Host website statis boleh terpisah dari jaringan perangkat.
- Website memakai React, TypeScript, Vite, Chart.js, dan `@supabase/supabase-js`. Website bisa dibuka lewat internet. Data hanya bisa dilihat oleh akun yang login dan diberi hak baca perangkat.
- Kirim satu sampel baru setiap 10 detik. Ambil nilai terbaru setiap 10 detik dan riwayat 1 jam setiap 30 detik. Tampilkan SOC, tegangan pack, arus, suhu MOS, waktu sampel terakhir, serta grafik SOC dan tegangan. Fitur versi pertama hanya pemantauan.

## Kontrak payload MQTT

Topik adalah `bms/v1/<device_id>/telemetry`. Gunakan `bms-01` untuk perangkat fisik dan `bms-test` untuk pengujian. Contoh berikut memakai waktu dan nilai dummy. Ganti `measured_at` dengan waktu UTC saat pengujian.

```json
{
  "schema_version": 1,
  "device_id": "bms-test",
  "sample_id": "test-001",
  "measured_at": "2026-12-07T08:30:00Z",
  "soc_pct": 78,
  "pack_voltage_v": 51.82,
  "pack_current_a": -4.25,
  "mos_temperature_c": 33.4
}
```

| Field | Aturan |
| --- | --- |
| `schema_version` | Bilangan bulat `1`. Tolak versi yang belum didukung. |
| `device_id` | ID perangkat terdaftar yang persis sama dengan ID pada topik. |
| `sample_id` | String unik per perangkat. Gunakan ID sesi boot acak dan nomor urut pada ESP32. Pakai ID yang sama saat pengiriman ulang sampel. |
| `measured_at` | Timestamp UTC ISO 8601 ketika frame BMS yang valid dibaca. |
| `soc_pct` | `battery.stateOfCharge`, bilangan bulat 0–100. |
| `pack_voltage_v` | `battery.packVoltage`, angka dalam volt. |
| `pack_current_a` | `battery.packCurrent`, angka dalam ampere. Positif berarti pengisian dan negatif berarti pelepasan. |
| `mos_temperature_c` | `battery.mosTemperature`, angka dalam derajat Celsius. Beri label Suhu MOS di dashboard. |

Supabase menambahkan `received_at` saat baris pertama kali tersimpan. Gunakan `measured_at` untuk urutan grafik dan umur data. Gunakan `received_at` untuk memeriksa keterlambatan pengiriman. Pertahankan timestamp awal jika sampel yang sama tiba kembali.

## Tahap 1 — Supabase dan dashboard lokal

1. Buat migrasi SQL untuk tiga tabel berikut. Tambahkan constraint tipe, field wajib, versi schema, rentang SOC, dan foreign key yang relevan.

   | Tabel | Kolom dan kunci |
   | --- | --- |
   | `devices` | `device_id` sebagai primary key dan `display_name`. |
   | `device_access` | `device_id` dan `user_id` dari Supabase Auth, dengan primary key gabungan. |
   | `battery_readings` | Seluruh field payload, `measured_at` dan `received_at` bertipe `timestamptz`, `received_at` dengan default `now()`, serta primary key `(device_id, sample_id)`. Tambahkan indeks `(device_id, measured_at DESC)`. |

2. Aktifkan RLS pada semua tabel. Beri grant `SELECT` yang diperlukan ke `authenticated`. Kebijakan `device_access` hanya mengizinkan pengguna melihat baris dengan `user_id = auth.uid()`. Kebijakan `devices` dan `battery_readings` memeriksa apakah akun memiliki akses melalui `device_access`. Cabut grant bawaan yang lebih luas jika ada. Role `service_role` perlu grant yang diperlukan untuk menyimpan sampel melalui Data API, termasuk `SELECT` dan `INSERT` sesuai kebutuhan operasi deduplikasi yang digunakan. Kelola akun dan pemetaan akses dari sisi admin. Untuk dashboard pribadi, nonaktifkan pendaftaran publik.
3. Buat akun uji dan daftarkan `bms-test`. Beri akun pertama akses, siapkan akun kedua tanpa akses, lalu isi sekitar 20 baris dummy dengan waktu relatif terhadap `now()` dalam satu jam terakhir. Siapkan SQL seed yang menerima UUID akun yang sudah dibuat. Pakai pola ID dummy yang mudah dikenali agar pengujian bisa diulang.
4. Buat website di `dashboard/`. Sediakan login dan logout, serta `.env.example` berisi `VITE_SUPABASE_URL` dan `VITE_SUPABASE_PUBLISHABLE_KEY`. Browser membaca data dengan publishable key dan sesi login Supabase. Filter query berdasarkan perangkat yang diizinkan oleh RLS. Ambil baris terbaru berdasarkan `measured_at` dan urutkan hasil query riwayat secara kronologis.
5. Tampilkan **Belum ada data** ketika hasil kosong, **Data belum diperbarui** ketika sampel terakhir lebih dari 30 detik, serta **Gagal memuat pembaruan** ketika query gagal. Pada kegagalan sementara, tampilkan nilai terakhir beserta waktunya. Hentikan polling dan bersihkan data sesi saat logout. Simpan waktu dalam UTC dan format tampilan menurut zona waktu browser.

**Kriteria uji.** Akun pertama melihat empat metrik dan grafik. Akun kedua serta pengunjung tanpa login tidak mendapat data. Sesi dashboard tidak bisa menulis telemetri. Menambah satu baris dummy baru memperbarui layar tanpa memuat ulang halaman. Logout membersihkan data dan perangkat dengan sampel lama mendapat status yang sesuai. Uji pada lebar layar HP dan jalankan build produksi.

[Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) · [Grant Data API](https://supabase.com/docs/guides/api/securing-your-api) · [Variabel Vite](https://vite.dev/guide/env-and-mode.html)

## Tahap 2 — Broker MQTT dan penyimpanan melalui Node-RED

1. Jalankan Mosquitto dengan autentikasi, tanpa akses anonim, dan TLS dengan validasi sertifikat. Batasi akun ESP32 untuk memublikasikan topik miliknya. Akun Node-RED boleh membaca topik yang diperlukan. Jika memakai klien MQTT dummy, beri izin tulis khusus untuk `bms-test`. Batasi akses editor Node-RED ke jaringan lokal, aktifkan `adminAuth`, dan jalankan kedua layanan otomatis setelah host restart.
2. Buat flow JSON yang dapat diimpor dengan alur `MQTT In → JSON → Validasi → HTTP Request → Periksa hasil`. Gunakan filter `bms/v1/+/telemetry`. Periksa kesesuaian topik dan `device_id`, versi schema, ID sampel, timestamp UTC yang valid, dan tipe serta rentang nilai. Tolak waktu yang jauh di masa depan. Foreign key menjadi pemeriksaan terakhir untuk perangkat yang belum terdaftar.
3. Kirim hanya kolom yang diizinkan melalui `POST /rest/v1/battery_readings`. Atur header `Content-Type: application/json`, `apikey` berisi nilai `SUPABASE_SECRET_KEY`, dan `Prefer: resolution=ignore-duplicates,return=minimal`. Simpan URL proyek dan `SUPABASE_SECRET_KEY` sebagai variabel lingkungan Node-RED. Biarkan Supabase membuat `received_at`. Deduplikasi memakai primary key gabungan.
4. Perlakukan `2xx` sebagai sukses. Coba ulang secara terbatas dengan jeda bertahap untuk timeout, `429`, atau `5xx` dan gunakan payload serta ID asli. Catat kegagalan konfigurasi seperti `401` atau `403`. Tangani kesalahan jaringan lewat node `Catch` dan status HTTP lewat percabangan hasil. Log perangkat, ID sampel, dan alasan kegagalan tanpa mencetak header rahasia atau memasukkannya ke flow ekspor.

**Kriteria uji.** Publikasikan sampel dummy ke `bms/v1/bms-test/telemetry` dan lihat nilai baru di dashboard. Publikasikan lagi dengan ID yang sama dan pastikan hanya satu baris yang tersimpan, dengan `received_at` awal. Coba JSON rusak, topik yang tidak cocok, dan SOC di luar rentang. Uji pembatasan topik dengan kredensial perangkat uji dan pastikan kegagalan HTTP terlihat di log.

[Konfigurasi Mosquitto](https://mosquitto.org/man/mosquitto-conf-5.html) · [Keamanan Node-RED](https://nodered.org/docs/user-guide/runtime/securing-node-red) · [API keys Supabase](https://supabase.com/docs/guides/getting-started/api-keys) · [PostgREST upsert](https://docs.postgrest.org/en/stable/references/api/tables_views.html)

## Tahap 3 — Firmware ESP32

1. Uji `main.cpp` melalui Serial Monitor 115200 baud. Jika aplikasi JK masih terhubung ke BMS, putuskan koneksinya selama tes. Konfirmasi versi Arduino ESP32 core dan pustaka BLE yang dipakai, lalu pilih pustaka MQTT yang mendukung TLS dan QoS 1 pada versi tersebut.
2. Tambahkan Wi-Fi, sinkronisasi waktu NTP, dan MQTT. Simpan kredensial Wi-Fi dan broker dalam konfigurasi lokal yang diabaikan Git. Sertakan contoh dengan placeholder. Validasi sertifikat broker. Percobaan ulang koneksi perlu timeout dan jeda agar pembacaan BLE tetap berjalan saat jaringan bermasalah.
3. Ambil snapshot setelah `updateBatteryStatus()` memproses frame valid. Buat timestamp sampel valid tersendiri. `lastCellFrameTime` pada kode juga dipakai untuk jadwal permintaan ulang dan tidak cukup sebagai penanda kesegaran. Pertahankan keluaran serial dan gunakan snapshot yang konsisten jika MQTT berjalan pada task terpisah.
4. Setelah waktu perangkat tersinkron, publikasikan sampel baru tiap 10 detik dengan QoS 1 dan `retain=false`. Jika BMS berhenti mengirim frame valid, berhenti memublikasikan pembacaan terakhir. Setelah jaringan pulih, lanjutkan dengan pengukuran baru. Versi awal menerima celah dalam riwayat selama periode tanpa koneksi.

**Kriteria uji.** Angka pembacaan valid cocok antara Serial Monitor, pesan MQTT, Supabase, dan dashboard. Putuskan Wi-Fi, broker, dan BLE secara bergantian. Dashboard menampilkan waktu sampel terakhir dan status kedaluwarsa, lalu kembali menampilkan data baru setelah pemulihan. Restart ESP32 dan pastikan ID sampel baru tidak bertabrakan dengan sesi sebelumnya. Catat versi board, core, dan pustaka yang dipakai saat build.

[Koeksistensi Wi-Fi dan BLE pada ESP32](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-guides/coexist.html)

## Tahap 4 — Deployment dan uji melalui internet

1. Jalankan `npm run build` di `dashboard/`. Pilih hosting statis HTTPS dengan folder hasil build `dist/`. Masukkan dua variabel publik Vite di konfigurasi build hosting. Kredensial penulisan disimpan di Node-RED.
2. Buka URL dashboard dari HP dengan data seluler. Uji login, nilai terbaru, pembaruan otomatis, grafik, dan logout. Uji dari jendela privat dan dengan akun kedua untuk memastikan data terlindungi.
3. Restart host MQTT dan Node-RED. Pastikan layanan jalan kembali, data baru diterima, dan dashboard tetap menunjukkan umur data yang benar selama jeda.
4. Catat kebijakan retensi setelah pengujian. Interval 10 detik menghasilkan sekitar 8.640 baris per hari untuk satu perangkat. Untuk riwayat harian atau mingguan, rencanakan query yang merangkum sampel menurut interval.

**Kriteria selesai.** HP di luar Wi-Fi lokal bisa membuka dashboard dan melihat telemetri nyata setelah login. Batas akses teruji. Riwayat dan status data tetap bisa dipahami ketika pengiriman berhenti. Layanan kembali menerima data setelah restart.

[Deploy website statis Vite](https://vite.dev/guide/static-deploy)

## Prompt untuk Claude

Jika Claude bisa membaca folder proyek, buka folder `D:\ELIN BMS Integrated` dan kirim prompt di bawah. Jika memakai Claude lewat browser tanpa akses folder lokal, unggah `PANDUAN_DASHBOARD_BMS.md` dan `main.cpp` ke chat yang sama dahulu.

```text
Baca PANDUAN_DASHBOARD_BMS.md dan main.cpp dari folder proyek atau lampiran.
Gunakan panduan tersebut sebagai spesifikasi arsitektur, payload, akses, dan pengujian.
Mulai dari Tahap 1, yaitu Supabase dan dashboard dengan data dummy.

Buat migrasi SQL, seed sampel, dashboard di folder dashboard/, .env.example,
dan langkah uji akses untuk akun yang diberi akses, akun tanpa akses,
serta pengunjung tanpa login. Gunakan placeholder untuk URL, UUID, dan kunci.
Jangan meminta saya menempelkan kunci rahasia ke chat.

Jalankan verifikasi yang bisa dilakukan di lingkungan ini. Ringkas file yang
dibuat, pemeriksaan yang benar-benar berjalan, dan langkah yang membutuhkan
akses ke akun Supabase saya. Setelah Tahap 1 terverifikasi, lanjutkan sesuai
urutan dalam panduan. Gunakan Bahasa Indonesia.
```
