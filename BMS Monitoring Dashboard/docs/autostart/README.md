# Autostart broker MQTT dan Node-RED BMS

Folder ini memasang broker Mosquitto proyek (TLS 8884) dan Node-RED BMS (editor
127.0.0.1:1881) sebagai dua **Scheduled Task Windows**. Keduanya berjalan sebagai SYSTEM
dengan trigger *At startup*, sehingga langsung aktif setelah host restart, termasuk saat
belum ada akun yang login. Tidak ada alat tambahan (NSSM) yang dipasang.

| File | Fungsi |
| --- | --- |
| `Pasang-Autostart.ps1` | Memasang atau memperbarui kedua task dan menyimpan rahasia Node-RED. Perlu administrator |
| `Kelola-Autostart.ps1` | Menjalankan `-Aksi Status`, `Henti`, `Mulai`, `MulaiUlang`, atau `Copot` |
| `Start-LayananBms.ps1` | Peluncur yang dijalankan task. Disalin ke `C:\ProgramData\ELIN-BMS\` saat pemasangan |

## Rancangan

| | Task `\ELIN BMS\Mosquitto 8884` | Task `\ELIN BMS\Node-RED 1881` |
| --- | --- | --- |
| Akun | `NT AUTHORITY\SYSTEM` | `NT AUTHORITY\SYSTEM` |
| Trigger | At startup | At startup |
| Program | `mosquitto.exe -c <salinan mosquitto-lan.conf>` | `node.exe <npm global>\node-red\red.js --userDir nodered/.local --settings nodered/settings.cjs` |
| Folder kerja | `D:\ELIN BMS Integrated` | `D:\ELIN BMS Integrated` |
| Sebelum start | Menunggu IP LAN pada baris `listener` aktif (maks. 5 menit) | Membaca rahasia dan mengisi variabel lingkungan proses |
| Log | `mqtt/.local/broker-autostart.{launcher,err,out}.log` | `nodered/.local/node-red-autostart.{launcher,err,out}.log` |

- **Path relatif tetap berlaku.** Broker dijalankan dengan folder kerja folder proyek, jadi
  `mqtt/.local/...` di `mosquitto-lan.conf` tidak perlu diubah ke path absolut.
- **Log broker.** Tanpa `-v`, mosquitto di Windows tidak menulis log. Karena itu, setiap kali
  broker start, peluncur menyalin `mosquitto-lan.conf` ke `C:\ProgramData\ELIN-BMS\run\broker.conf`
  dan menambahkan `log_dest stderr` serta `log_type` error/warning/notice/information. Log
  `-v`, yang mencatat setiap PUBLISH, tidak dipakai agar ukuran log tidak membengkak. Ubah
  `mosquitto-lan.conf`, bukan salinannya, lalu jalankan `-Aksi MulaiUlang`.
- **Node-RED.** Peluncur mengisi `BMS_MQTT_PORT=8884` dan `BMS_MQTT_HOST=127.0.0.1`.
  `BMS_MQTT_CA_PATH` diambil dari baris `cafile`, atau dari `certfile` bila `cafile` tidak ada,
  di konfigurasi broker. Ini berlaku untuk sertifikat *self-signed* yang menjadi CA-nya
  sendiri. Isi `-CaPath` saat pemasangan bila Node-RED memerlukan file lain.
- **Rahasia** (`NODE_RED_ADMIN_HASH`, `NODE_RED_CREDENTIAL_SECRET`, `SUPABASE_URL`,
  `SUPABASE_SECRET_KEY`) disimpan di `C:\ProgramData\ELIN-BMS\nodered-env.bin`. File itu
  terenkripsi DPAPI LocalMachine dan folder tersebut hanya bisa dibuka SYSTEM dan
  Administrators. Tidak ada rahasia yang ditulis ke folder proyek atau dicetak ke layar.
- **Pemulihan.** Bila mosquitto/node berhenti, peluncur menyalakannya lagi. Jedanya mulai
  10 s dan berlipat sampai 5 menit bila proses berhenti berulang dalam waktu kurang dari
  5 menit. PID anak dicatat di `C:\ProgramData\ELIN-BMS\run\*.pid`. Dengan begitu, proses
  yang tertinggal setelah task dihentikan bisa dibersihkan.
- **Layanan Windows `mosquitto` bawaan** (port 1883, hanya localhost) dibiarkan apa adanya.
  Layanan itu tidak bentrok dengan 8884. Untuk menonaktifkannya, jalankan dari PowerShell
  administrator: `Stop-Service mosquitto; Set-Service mosquitto -StartupType Manual`.

## Pemasangan

0. **Izin baca untuk SYSTEM.** `mosquitto_passwd` membuat `mqtt/.local/passwords` dengan ACL
   khusus akun pembuatnya. Broker yang berjalan sebagai SYSTEM lalu gagal dengan
   `password-file: Error: Unable to open pwfile` (kode keluar 13). Jalankan perintah berikut
   dari PowerShell biasa dengan akun pemilik file. Perintah ini juga perlu diulang setiap kali
   `mosquitto_passwd -c` membuat ulang file itu:

   ```powershell
   icacls 'D:\ELIN BMS Integrated\mqtt\.local\passwords' /inheritance:r /grant '*S-1-5-18:(R)'
   ```

   `/inheritance:r` wajib disertakan. Tanpa opsi itu, `icacls /grant` mengaktifkan kembali
   izin turunan folder, sehingga file kata sandi bisa dibaca semua akun lokal (teramati pada
   8 Desember 2026). Hasil yang benar menurut `icacls <file>`: hanya `NT AUTHORITY\SYSTEM:(R)`
   dan `<akun Anda>:(F)`, tanpa baris `(I)`. Peluncur memeriksa keterbacaan `password_file`,
   `acl_file`, `certfile`, `keyfile`, dan `cafile` sebelum broker start. Bila ada yang tidak
   terbaca, `broker-autostart.launcher.log` menulis baris `... tidak terbaca oleh NT AUTHORITY\SYSTEM`.
1. Buka **Windows PowerShell** lewat **Run as administrator**, dengan akun `USER` yang
   biasa menjalankan Node-RED. Akun ini diperlukan karena `nodered/.local/credential-secret.clixml`
   hanya bisa dibuka akun pembuatnya.
2. Jalankan:

   ```powershell
   Set-Location -LiteralPath 'D:\ELIN BMS Integrated'
   .\docs\autostart\Pasang-Autostart.ps1
   ```

   Skrip mengambil hash admin dari `nodered/.local/admin.hash` dan frasa enkripsi dari
   `credential-secret.clixml`. Bila salah satunya tidak terbaca, skrip memintanya lewat
   `Read-Host`. Setelah itu, isi **Project URL Supabase** dan **secret key `sb_secret_...`**.
   Frasa enkripsi harus sama dengan yang dipakai sekarang. Jika berbeda, kata sandi broker
   di `flows_cred.json` tidak terbaca dan node MQTT gagal login.
3. Pilih salah satu cara untuk menyalakan layanan:
   - **Restart host.** Cara ini sekaligus menjadi uji sebenarnya (lihat
     `docs/TAHAP4_DEPLOYMENT.md` bagian 8A).
   - **Tanpa restart.** Tutup terminal broker dan Node-RED manual (Ctrl+C), lalu jalankan
     `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Mulai`.

   `Pasang-Autostart.ps1 -MulaiSekarang` juga menyalakan task, tetapi hanya bila port 8884
   dan 1881 sudah kosong. Skrip tidak pernah mematikan proses manual.

## Pemeriksaan

```powershell
Get-NetTCPConnection -State Listen -LocalPort 8884,1881 -ErrorAction SilentlyContinue |
    Select-Object LocalAddress,LocalPort,OwningProcess
.\docs\autostart\Kelola-Autostart.ps1 -Aksi Status
Get-Content -LiteralPath mqtt/.local/broker-autostart.err.log -Tail 20 -Wait
Get-Content -LiteralPath nodered/.local/node-red-autostart.out.log -Tail 20 -Wait
```

Hasil yang diharapkan:

- Port 8884 Listen di 127.0.0.1 dan IP LAN, sedangkan port 1881 Listen di 127.0.0.1.
- Log broker berisi `Opening ipv4 listen socket on port 8884`, lalu `New client connected ... as bms-01`.
- Log Node-RED berisi `Started flows`.

`Kelola-Autostart.ps1 -Aksi Status` dapat dijalankan tanpa administrator. Akun biasa mungkin
tidak bisa melihat task milik SYSTEM. Untuk melihat kolom status task, buka PowerShell
administrator.

## Operasi sehari-hari

| Kebutuhan | Perintah (PowerShell administrator, di folder proyek) |
| --- | --- |
| Menghentikan keduanya, mis. sebelum menjalankan manual | `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Henti` |
| Menyalakan lagi | `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Mulai` |
| Menerapkan perubahan `mosquitto-lan.conf`, sertifikat, akun MQTT, atau `settings.cjs` | `.\docs\autostart\Kelola-Autostart.ps1 -Aksi MulaiUlang` |
| Mengganti secret key Supabase, hash admin, atau frasa enkripsi | `.\docs\autostart\Pasang-Autostart.ps1`, lalu `-Aksi MulaiUlang`. Salin kunci dengan tombol **Copy** di Supabase. Teks yang disorot di dashboard hanya versi tersamar (18 karakter), dan skrip menolaknya. Bila menempel ke prompt tidak bisa, tekan Copy, lalu jalankan `Pasang-Autostart.ps1 -SupabaseUrl https://<ref>.supabase.co -KunciDariClipboard`. Kunci dibaca dari clipboard, lalu clipboard dikosongkan |
| Node-RED mencatat `write_failed … 401` | `.\docs\autostart\Kelola-Autostart.ps1 -Aksi UjiSupabase`: menampilkan panjang nilai tersimpan dan menguji kunci ke Supabase tanpa mencetak rahasia |
| Memperbarui peluncur setelah file di folder ini diedit | `.\docs\autostart\Pasang-Autostart.ps1 -PakaiRahasiaLama`, lalu `-Aksi MulaiUlang` |
| Menghapus autostart | `.\docs\autostart\Kelola-Autostart.ps1 -Aksi Copot` (tambahkan `-HapusRahasia` untuk menghapus `nodered-env.bin`) |

Deploy flow dari editor Node-RED tidak memerlukan restart.

## Batasan dan risiko

- **Hak SYSTEM.** Node-RED berjalan sebagai SYSTEM, sehingga *function node* di editor juga
  berjalan dengan hak SYSTEM. Editor hanya terikat ke 127.0.0.1 dan memakai `adminAuth`.
  Jaga kata sandi `admin-bms`.
- **Folder proyek bisa diubah semua akun login.** ACL `D:\` memberi *Authenticated Users*
  hak Modify. Akibatnya, `nodered/settings.cjs`, `nodered/.local/node_modules`, dan
  konfigurasi broker yang dibaca oleh proses SYSTEM bisa diubah akun lokal lain. Peluncur
  sendiri disalin ke folder terkunci. Di laptop satu pengguna, risiko ini diterima. Bila host
  dipakai bersama, batasi ACL folder proyek.
- **IP LAN.** Saat ini IP LAN berasal dari DHCP (`IP-LAN-BROKER` pada 8 Desember 2026),
  dan broker mengikat listener ke alamat tersebut. Jika DHCP memberi IP lain, listener LAN
  gagal: peluncur menunggu 5 menit, lalu mencoba terus. Buat reservasi DHCP atau IP tetap
  (lihat Tahap 2, bagian ESP32).
- **Jaringan Wi-Fi saat boot.** Broker hanya bisa start bila laptop tersambung ke Wi-Fi yang
  sama dengan ESP32 (**SSID-HOTSPOT**). Pada uji 8 Desember 2026, Windows sempat tersambung ke
  SSID-LAIN setelah boot. Profil SSID-LAIN lalu diubah ke *Connect manually*. Bila
  `broker-autostart.launcher.log` berisi `Menunggu IP …`, cek `netsh wlan show interfaces`,
  lalu jalankan `netsh wlan connect name=SSID-HOTSPOT`. Broker start sendiri begitu IP muncul.
- **Fast Startup** pada host ini nonaktif (`HiberbootEnabled = 0`, diperiksa 8 Desember 2026).
  Jadi Shut down maupun Restart menjalankan boot penuh dan trigger *At startup*. Jika Fast
  Startup diaktifkan, uji ulang skenario Shut down.
- **Sleep/hibernate.** Setelah laptop bangun, proses melanjutkan jalannya. Task tidak
  dijalankan ulang.
- **Konflik port.** Selama task aktif, broker dan Node-RED manual (Terminal 1/2 di Tahap 2)
  gagal mengikat port. Hentikan task dulu dengan `-Aksi Henti`.
- **Hasil uji (8 Desember 2026).** Task dipasang, lalu host di-restart. Node-RED langsung
  aktif di 127.0.0.1:1881. Broker awalnya gagal karena ACL `passwords` (lihat langkah 0).
  Setelah izin baca SYSTEM ditambahkan, peluncur menyalakan broker sendiri pada percobaan
  berikutnya (00.47). Port 8884 aktif di 127.0.0.1 dan IP LAN, dengan koneksi dari Node-RED
  dan ESP32. Supabase sempat menolak dengan 401 karena kunci tersimpan terpotong. Setelah
  kunci utuh dipasang (`-KunciDariClipboard`, diverifikasi dengan `-Aksi UjiSupabase`),
  sampel diterima dengan status 201 (01.20). Pada restart kedua (boot 01.25), Node-RED dan
  peluncur broker naik sendiri. Broker baru start pukul 01.27.33, setelah laptop dipindah
  dari SSID-LAIN ke SSID-HOTSPOT. Setelah itu ESP32 dan Node-RED langsung tersambung, dan
  Supabase menerima sampel dengan status 201.
- **Kunci privat broker.** `mqtt/.local/broker.key` (dan `broker-lan.key`) mewarisi ACL
  folder, sehingga bisa dibaca semua akun lokal. Pada host bersama, batasi seperti
  `passwords`: `/inheritance:r` lalu beri SYSTEM baca dan pemilik penuh.
