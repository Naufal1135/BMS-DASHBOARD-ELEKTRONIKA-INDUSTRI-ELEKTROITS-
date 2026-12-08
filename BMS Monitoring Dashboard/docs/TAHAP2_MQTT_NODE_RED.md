# Tahap 2 — MQTT dan Node-RED

Mulai dari PowerShell 7 pada folder `D:\ELIN BMS Integrated`. Uji ini memakai perangkat dummy `bms-test` yang sudah ada dari Tahap 1. Siapkan tiga terminal, masing-masing untuk Mosquitto, Node-RED, dan pengiriman sampel.

Terminal 1 dan 2 dipakai untuk penyiapan dan uji manual. Untuk operasi sehari-hari, broker dan Node-RED dijalankan otomatis saat host menyala (lihat [Autostart setelah host restart](#autostart-setelah-host-restart)). Bila autostart sudah terpasang, jalankan `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Henti` dari PowerShell administrator sebelum memakai Terminal 1/2. Tanpa langkah ini, port 8884/1881 sudah terpakai.

## Terminal 1 — Jalankan broker

Tutup terminal broker lama jika sudah menggunakan port 8883 untuk proyek ini. Konfigurasi contoh mendengarkan di `127.0.0.1:8883`, sehingga perangkat lain di jaringan belum bisa mengaksesnya.

```powershell
Set-Location -LiteralPath 'D:\ELIN BMS Integrated' -ErrorAction Stop
if (-not (Test-Path -LiteralPath 'mqtt/.local/broker.pem')) {
    .\mqtt\New-BrokerCertificate.ps1
}
if (-not (Test-Path -LiteralPath 'mqtt/.local/broker.pem') -or
    -not (Test-Path -LiteralPath 'mqtt/.local/broker.key')) {
    throw 'Pembuatan sertifikat belum selesai. Periksa pesan OpenSSL sebelum membuat akun MQTT.'
}
$mosquitto = 'C:\Program Files\mosquitto'
$passwordFile = 'mqtt/.local/passwords'
if (Test-Path -LiteralPath $passwordFile) {
    & "$mosquitto\mosquitto_passwd.exe" $passwordFile bms-test
} else {
    & "$mosquitto\mosquitto_passwd.exe" -c $passwordFile bms-test
}
& "$mosquitto\mosquitto_passwd.exe" $passwordFile node-red-bms
& "$mosquitto\mosquitto.exe" -c mqtt/mosquitto.conf -v
```

Gunakan kata sandi yang berbeda untuk tiap akun. Jalankan pembuatan sertifikat satu kali, lalu gunakan kembali `mqtt/.local/broker.pem` dan `broker.key` yang sudah dibuat. Folder `mqtt/.local` diabaikan Git. Sertifikat `broker.pem` dipakai untuk verifikasi oleh klien MQTT, sedangkan `broker.key` tetap pada host broker.

## Terminal 2 — Jalankan Node-RED terpisah

Buat hash kata sandi editor menggunakan `node-red admin hash-pw`. Salin hash yang dihasilkan. Gunakan kata sandi editor tersebut saat login sebagai `admin-bms`. Pilih satu nilai panjang dan tetap untuk enkripsi kredensial Node-RED agar konfigurasi yang disimpan bisa dibaca kembali setelah restart.

```powershell
Set-Location -LiteralPath 'D:\ELIN BMS Integrated' -ErrorAction Stop
$env:NODE_RED_ADMIN_HASH = Read-Host -MaskInput 'Hash admin-bms'
$env:NODE_RED_CREDENTIAL_SECRET = Read-Host -MaskInput 'Frasa enkripsi kredensial Node-RED'
$env:SUPABASE_URL = Read-Host 'Project URL HTTPS Supabase'
$env:SUPABASE_SECRET_KEY = Read-Host -MaskInput 'Secret key Supabase sb_secret_...'
$env:BMS_MQTT_CA_PATH = (Resolve-Path mqtt/.local/broker.pem).Path
node-red --userDir nodered/.local --settings nodered/settings.cjs
```

1. Buka [editor Node-RED lokal](http://127.0.0.1:1881/).
2. Pilih **Menu → Import**, lalu impor `nodered/flows/bms-to-supabase.json`.
3. Buka node **Telemetri v1**, lalu edit broker **Mosquitto BMS TLS**. Pada tab **Security**, isi username `node-red-bms` dan kata sandi akun broker tersebut.
4. Klik **Deploy**. Tunggu status **connected** pada node MQTT. Konfigurasi ini memakai user directory terpisah dari instalasi Node-RED biasa. Saat menjalankannya kembali, `flows.json` di user directory sudah memuat hasil deploy, sehingga cukup isi kembali variabel terminal dan jalankan perintah start.

Kunci `sb_secret_...` hanya masuk ke proses Node-RED. Kunci publik dashboard tetap berasal dari konfigurasi dashboard yang sudah ada. HTTP request menggunakan header `apikey`, deduplikasi dengan primary key `(device_id, sample_id)`, dan membatasi retry menjadi tiga kali setelah percobaan awal.

## Terminal 3 — Kirim dan periksa sampel

```powershell
Set-Location -LiteralPath 'D:\ELIN BMS Integrated' -ErrorAction Stop
$env:BMS_TEST_MQTT_PASSWORD = Read-Host -MaskInput 'Kata sandi MQTT bms-test'
node mqtt/publish-dummy.cjs
Remove-Item Env:BMS_TEST_MQTT_PASSWORD
```

Skrip menggunakan pustaka MQTT yang sudah terpasang bersama Node-RED melalui npm. Untuk instalasi Node-RED di lokasi lain, isi `NODE_RED_MODULE_DIR` dengan folder paket `node-red`. Skrip mengirim sampel SOC 78, mengirim ulang ID yang sama dengan SOC 90, lalu mengirim sampel SOC 101 dengan akhiran `-invalid`.

Di Supabase SQL Editor, ganti nilai `mqtt-test-GANTI_ID` dengan ID yang tercetak.

```sql
select sample_id, soc_pct, measured_at, received_at
from public.battery_readings
where device_id = 'bms-test'
  and sample_id in ('mqtt-test-GANTI_ID', 'mqtt-test-GANTI_ID-invalid');
```

Hasil yang diharapkan adalah tepat satu baris dengan SOC **78**. Dashboard akun pertama menampilkan pembacaan tersebut jika itu sampel terbaru. Node-RED mencatat bahwa Supabase menerima permintaan dan menampilkan alasan penolakan sampel di luar rentang. Respons sukses untuk permintaan duplikat berarti permintaannya diproses dengan kebijakan abaikan duplikat. Gunakan hasil SQL untuk memastikan baris asli tetap ada.

## Autostart setelah host restart

Broker proyek (`mqtt/.local/mosquitto-lan.conf`, TLS 8884 di loopback dan IP LAN) dan Node-RED BMS dipasang sebagai dua Scheduled Task Windows: `\ELIN BMS\Mosquitto 8884` dan `\ELIN BMS\Node-RED 1881`. Keduanya berjalan sebagai SYSTEM dengan trigger *At startup*, jadi aktif tanpa menunggu login. Rincian rancangan, risiko, dan operasi ada di [`docs/autostart/README.md`](autostart/README.md).

Broker berjalan sebagai SYSTEM, sedangkan `mosquitto_passwd` membuat file `passwords` yang hanya bisa dibaca pembuatnya. Karena itu, beri SYSTEM izin baca lebih dulu. Ulangi langkah ini setiap kali `mosquitto_passwd -c` membuat ulang file tersebut. Tanpa langkah ini, broker berhenti dengan `Unable to open pwfile` (kode 13). `/inheritance:r` mencegah file ikut terbaca semua akun:

```powershell
icacls 'D:\ELIN BMS Integrated\mqtt\.local\passwords' /inheritance:r /grant '*S-1-5-18:(R)'
```

Lalu pasang sekali dari **Windows PowerShell → Run as administrator** dengan akun yang biasa menjalankan Node-RED:

```powershell
Set-Location -LiteralPath 'D:\ELIN BMS Integrated'
.\docs\autostart\Pasang-Autostart.ps1
```

- Hash admin dan frasa enkripsi kredensial dibaca dari `nodered/.local/admin.hash` dan `credential-secret.clixml`. Jika file tidak terbaca, skrip memintanya lewat `Read-Host`. URL Supabase dan `sb_secret_...` diketik saat diminta. Semua nilai disimpan terenkripsi (DPAPI LocalMachine) di `C:\ProgramData\ELIN-BMS\nodered-env.bin`, di luar folder proyek.
- Task Node-RED mengisi `BMS_MQTT_PORT=8884` dan `BMS_MQTT_HOST=127.0.0.1`. `BMS_MQTT_CA_PATH` diambil dari `cafile`/`certfile` di konfigurasi broker. Default 8883 di `settings.cjs` tidak lagi berpengaruh.
- Nyalakan dengan restart host. Cara lain: tutup Terminal 1/2 manual, lalu jalankan `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Mulai`.
- Cek: `Get-NetTCPConnection -State Listen -LocalPort 8884,1881` harus menampilkan 8884 (127.0.0.1 dan IP LAN) dan 1881 (127.0.0.1). Log ada di `mqtt/.local/broker-autostart.*.log` dan `nodered/.local/node-red-autostart.*.log`.
- Setelah mengubah konfigurasi broker, sertifikat, akun MQTT, atau `settings.cjs`, jalankan `Kelola-Autostart.ps1 -Aksi MulaiUlang`. Setelah mengganti rahasia, jalankan ulang `Pasang-Autostart.ps1`, lalu `-Aksi MulaiUlang`. Deploy flow dari editor tidak perlu restart.
- Layanan Windows `mosquitto` bawaan (port 1883) bukan broker proyek dan dibiarkan apa adanya.
- Broker menunggu IP LAN pada `listener`, sehingga laptop harus tersambung ke Wi-Fi yang sama dengan ESP32 (SSID-HOTSPOT). Profil SSID-LAIN disetel *Connect manually* agar tidak dipilih otomatis saat boot.

## Saat menambahkan ESP32 di Tahap 3

1. Siapkan alamat IPv4 LAN tetap untuk broker. Di konfigurasi broker, ikat listener ke IP LAN tersebut. Gunakan `-BrokerIPv4 <IP-LAN>` saat membuat sertifikat yang mencakup alamat itu.
2. Atur `BMS_MQTT_HOST` di terminal Node-RED ke alamat yang dipakai broker. Untuk autostart, gunakan `Pasang-Autostart.ps1 -PakaiRahasiaLama -MqttHost <alamat>`. Jika sertifikat diganti, gunakan sertifikat baru di kedua klien sebelum menghubungkan ulang.
3. Buat kredensial `bms-01` dengan `mosquitto_passwd` tanpa opsi `-c`. ACL untuk perangkat tersebut sudah tersedia. Daftarkan `bms-01` di Supabase dan beri akun dashboard akses.
4. Jika Windows Firewall memerlukan aturan, batasi koneksi masuk port 8883 ke jaringan privat lokal atau IP ESP32. Editor Node-RED tetap terikat ke loopback.

[Konfigurasi Mosquitto](https://mosquitto.org/man/mosquitto-conf-5.html) · [Node-RED adminAuth](https://nodered.org/docs/user-guide/runtime/securing-node-red) · [Supabase API keys](https://supabase.com/docs/guides/getting-started/api-keys)
