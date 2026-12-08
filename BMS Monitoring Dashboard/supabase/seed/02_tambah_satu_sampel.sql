-- =====================================================================
-- Tambah SATU sampel dummy baru untuk bms-test (uji pembaruan otomatis).
-- Jalankan di SQL Editor saat dashboard terbuka; dalam <= 10 detik
-- metrik dan waktu sampel terakhir di dashboard harus berubah tanpa
-- memuat ulang halaman. Status "Data belum diperbarui" hilang, lalu
-- muncul lagi 30 detik kemudian karena tidak ada sampel berikutnya.
-- =====================================================================

insert into public.battery_readings (
  device_id, sample_id, schema_version, measured_at,
  soc_pct, pack_voltage_v, pack_current_a, mos_temperature_c
)
values (
  'bms-test',
  'manual-' || to_char(clock_timestamp() at time zone 'UTC', 'YYYYMMDD"T"HH24MISS'),
  1,
  now(),
  66,
  51.37,
  2.15,        -- positif = sedang diisi, supaya perubahan mudah terlihat
  35.8
)
returning device_id, sample_id, measured_at, received_at;
