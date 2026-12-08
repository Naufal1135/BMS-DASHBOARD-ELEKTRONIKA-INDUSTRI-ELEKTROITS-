# ELIN BMS Integrated — dashboard online JK BMS

Pemantauan satu baterai JK BMS `JK-BD6A24S10P` lewat ESP32 DevKit V1.

```text
JK BMS → BLE → ESP32 → MQTT → Mosquitto → Node-RED → HTTPS → Supabase
                                                               ↑
HP / laptop → Dashboard web lewat HTTPS → Supabase Data API ────┘
```

Spesifikasi: `PANDUAN_DASHBOARD_BMS.md`.

Dashboard publik: **<https://elin-bms-dashboard.pages.dev>** (login dengan akun yang diberi akses).
Deploy ulang: `npm run deploy` di `dashboard/`.

| Tahap | Status | Dokumen |
| --- | --- | --- |
| 1. Supabase + dashboard (data dummy) | 14 skenario uji akses lulus | `docs/TAHAP1_SUPABASE_DASHBOARD.md` |
| 2. Mosquitto + Node-RED | Uji dummy sampai Supabase lulus, hasil bisa dibaca akun dashboard | `docs/TAHAP2_MQTT_NODE_RED.md` |
| 3. Firmware ESP32 (Wi-Fi, NTP, MQTT) | Diunggah ke COM13, sampel asli bms-01 terbaca dari Supabase | `docs/TAHAP3_ESP32.md` |
| 4. Deployment HTTPS | Live di <https://elin-bms-dashboard.pages.dev> (Cloudflare Pages). HTTPS + http→https lulus, `dist/` bebas rahasia, uji Data API 14/14 lulus. Uji HP & restart menunggu pemilik | `docs/TAHAP4_DEPLOYMENT.md` |

## Struktur folder

```text
main.cpp                         firmware ESP32 (BLE → Serial), belum diubah
supabase/migrations/             skema, grant, RLS
supabase/seed/                   data dummy bms-test
supabase/tests/                  uji akses SQL
dashboard/                       website React + TypeScript + Vite
mqtt/                            konfigurasi broker, ACL, dan skrip sertifikat
nodered/                         flow impor dan konfigurasi editor lokal
firmware/                        konfigurasi contoh dan skrip build ESP32
main/                            proyek PlatformIO untuk firmware yang sama
docs/                            panduan per tahap (docs/autostart/: autostart broker + Node-RED)
```

## Kontrak payload (schema_version 1)

Topik `bms/v1/<device_id>/telemetry`, QoS 1, `retain=false`.

| Field | Sumber di `main.cpp` |
| --- | --- |
| `soc_pct` | `battery.stateOfCharge` |
| `pack_voltage_v` | `battery.packVoltage` |
| `pack_current_a` | `battery.packCurrent` (+ pengisian, − pelepasan) |
| `mos_temperature_c` | `battery.mosTemperature` |

Ditambah `schema_version`, `device_id`, `sample_id`, dan `measured_at` (UTC). Supabase
mengisi `received_at`.

## Rahasia

Tidak ada kunci di repo. `.env.local` dan `uji-akses.local.env` (dashboard) diabaikan Git.
Cloudflare Pages hanya menerima isi `dashboard/dist/` yang sudah lulus `npm run cek-dist`.
Secret key Supabase hanya disimpan di Node-RED (Tahap 2).

Di dokumen, nama Wi-Fi dan IP lokal ditulis sebagai placeholder:

| Placeholder | Arti |
| --- | --- |
| `SSID-HOTSPOT` | Wi-Fi yang dipakai bersama oleh ESP32 dan laptop broker |
| `SSID-LAIN` | Wi-Fi lain yang tidak boleh tersambung otomatis |
| `IP-LAN-BROKER` | IP LAN laptop broker |
| `IP-ESP32` | IP ESP32 |
| `IP-JARINGAN-LAIN` | IP laptop di Wi-Fi lain |

Setelah clone, buat sendiri file lokal berikut. Semuanya sudah diabaikan oleh `.gitignore`:

| File lokal | Dibuat dari |
| --- | --- |
| `dashboard/.env.local` | `dashboard/.env.example` |
| `dashboard/uji-akses.local.env` | `dashboard/uji-akses.example.env` |
| `firmware/.local/bms_network_config.h` dan `main/include/bms_network_config.h` | `firmware/bms_network_config.example.h` |
| `mqtt/.local/` (sertifikat, kunci, `passwords`, konfigurasi LAN) | `mqtt/New-BrokerCertificate.ps1`, `mosquitto_passwd`, Tahap 2 |
| `nodered/.local/` (user directory Node-RED) | Tahap 2 |
