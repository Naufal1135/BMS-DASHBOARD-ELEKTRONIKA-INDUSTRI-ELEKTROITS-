# Tahap 3 — Kirim pembacaan ESP32 ke dashboard

Firmware membaca JK BMS lewat BLE dan mengirim pembacaan yang masih baru ke topik **bms/v1/bms-01/telemetry**. Pengiriman memakai MQTT TLS, QoS 1, dan retain nonaktif. Waktu pengukuran diambil setelah frame valid diterima dan jam ESP32 disinkronkan melalui NTP. Pembacaan Serial Monitor tetap tersedia di 115200 baud.

Uji pada 7 Desember 2026 lewat COM13 menghasilkan tiga sampel asli dengan selang 10–11 detik. Mosquitto menerima pesan via TLS, Node-RED mendapat HTTP 201, dan akun dashboard bisa membaca baris perangkat bms-01 di Supabase. Pada JK BMS, dua karakteristik dengan UUID FFE1 dapat memiliki handle terpisah untuk tulis dan notifikasi. Firmware memilihnya berdasarkan properti masing-masing. [Protokol BLE JK BMS](https://github.com/syssi/esphome-jk-bms/blob/main/docs/protocol-design-ble.md)

## Persiapan

1. Hubungkan komputer broker dan ESP32 ke jaringan Wi-Fi yang sama. Catat alamat IPv4 LAN komputer. Broker Tahap 2 berjalan di loopback 127.0.0.1:8884. Untuk ESP32, tambahkan listener pada alamat LAN di **instans broker yang sama**, dengan sertifikat TLS yang mencakup alamat tersebut. Pertahankan listener loopback untuk Node-RED.
2. Tambahkan akun MQTT **bms-01** ke password file Mosquitto tanpa opsi pembuat file baru. ACL untuk topik perangkat sudah ada dalam mqtt/bms.acl. Pastikan jaringan mengizinkan ESP32 menghubungi host pada port MQTT TLS dan bahwa editor Node-RED tetap terikat ke localhost.
3. Jalankan [SQL pendaftaran perangkat](../supabase/seed/04_daftar_bms_01.sql) di Supabase SQL Editor. Ini membuat perangkat bms-01 dan memberi hak baca kepada akun yang sudah diberi akses ke bms-test.
4. Lengkapi firmware/.local/bms_network_config.h menggunakan [contoh konfigurasi](../firmware/bms_network_config.example.h). Isi URI mqtts dengan IP LAN, kata sandi MQTT bms-01, dan sertifikat publik broker. Folder .local dan hasil build berisi konfigurasi perangkat. Simpan keduanya secara lokal.

## Build dan uji perangkat

Firmware ini memakai NimBLE-Arduino 2.6.0. Unduh arsip kode sumber versi itu dan ekstrak ke `firmware/.local/libraries/NimBLE-Arduino-2.6.0` agar skrip build dapat menemukannya. [Rilis NimBLE-Arduino 2.6.0](https://github.com/h2zero/NimBLE-Arduino/releases/tag/2.6.0)

Jalankan perintah berikut dari folder proyek untuk staging sketch dan kompilasi pada Arduino ESP32 core yang terpasang.

    .\firmware\Build-BmsFirmware.ps1

Build memakai profil **ESP32 Dev Module** dengan flash 4 MB, mode DIO, dan partisi **Minimal SPIFFS**. Partisi ini menyediakan 1.9 MB untuk aplikasi, cukup untuk gabungan BLE, Wi-Fi, dan MQTT TLS pada board ini. Perubahan tabel partisi bisa memengaruhi isi penyimpanan flash yang sudah ada.

Hubungkan ESP32 lewat USB data. Identifikasi port yang muncul atau hilang pada saat board dipasang atau dilepas. Buka sketch firmware/.local/BmsGateway/BmsGateway.ino di Arduino IDE dan pilih profil serta opsi yang sama sebelum mengunggah ke port yang sudah terverifikasi. Tutup koneksi aplikasi JK di ponsel selama pengujian BLE.

Di Serial Monitor pada 115200 baud, periksa apakah Wi-Fi tersambung dan pembacaan BMS tetap muncul. Periksa status koneksi di broker, respons HTTP di Node-RED, dan baris perangkat bms-01 di Supabase. Pastikan dashboard menampilkan sampel baru sekitar setiap 10 detik setelah koneksi stabil. Putuskan Wi-Fi dan BLE secara bergantian untuk menguji bahwa timestamp berhenti maju ketika data tidak terkirim dan kembali maju setelah perangkat pulih.
