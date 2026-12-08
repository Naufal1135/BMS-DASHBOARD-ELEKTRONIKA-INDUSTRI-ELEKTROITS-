-- Hapus semua sampel dummy bms-test (seed-*, manual-*, test-*).
-- Akun, perangkat, dan data bms-01 tidak disentuh.
delete from public.battery_readings
where device_id = 'bms-test'
  and (sample_id like 'seed-%' or sample_id like 'manual-%' or sample_id like 'test-%')
returning sample_id;
