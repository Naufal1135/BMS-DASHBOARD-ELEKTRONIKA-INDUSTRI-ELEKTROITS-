-- =====================================================================
-- Migrasi Tahap 1 — dashboard JK BMS (JK-BD6A24S10P)
--
-- Tabel  : devices, device_access, battery_readings
-- Akses  : RLS aktif di semua tabel.
--          authenticated  -> hanya SELECT, dan hanya perangkat yang
--                            dipetakan ke akunnya di device_access.
--          anon           -> tidak punya grant apa pun.
--          service_role   -> SELECT + INSERT battery_readings (dipakai
--                            Node-RED lewat Data API); SELECT tabel lain.
--          Pemetaan akun dan perangkat dikelola admin lewat SQL Editor.
--
-- Jalankan sekali di Supabase: SQL Editor -> tempel isi file -> Run,
-- atau `supabase db push` bila memakai Supabase CLI.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. devices
-- ---------------------------------------------------------------------
create table public.devices (
  device_id    text primary key
               check (device_id ~ '^[a-z0-9][a-z0-9-]{0,62}$'),
  display_name text not null
               check (char_length(btrim(display_name)) between 1 and 100),
  created_at   timestamptz not null default now()
);

comment on table public.devices is
  'Perangkat BMS terdaftar. device_id sama dengan segmen <device_id> pada topik bms/v1/<device_id>/telemetry.';

-- ---------------------------------------------------------------------
-- 2. device_access  (akun Supabase Auth -> perangkat yang boleh dibaca)
-- ---------------------------------------------------------------------
create table public.device_access (
  device_id  text not null
             references public.devices (device_id) on delete cascade,
  user_id    uuid not null
             references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (device_id, user_id)
);

-- Kebijakan RLS mencari berdasarkan user_id; PK diawali device_id.
create index device_access_user_id_idx on public.device_access (user_id, device_id);

comment on table public.device_access is
  'Hak baca perangkat per akun. Diisi admin; pengguna hanya melihat baris miliknya.';

-- ---------------------------------------------------------------------
-- 3. battery_readings  (satu baris = satu payload MQTT schema_version 1)
-- ---------------------------------------------------------------------
create table public.battery_readings (
  device_id         text not null
                    references public.devices (device_id) on delete restrict,
  sample_id         text not null
                    check (sample_id ~ '^[A-Za-z0-9._:-]{1,64}$'),
  schema_version    smallint not null
                    check (schema_version = 1),
  -- Waktu frame BMS valid dibaca (UTC). Batas bawah menolak jam ESP32
  -- yang belum tersinkron NTP (1970-01-01 dst.).
  measured_at       timestamptz not null
                    check (measured_at >= timestamptz '2025-01-01 00:00:00+00'),
  -- Diisi server saat baris pertama kali tersimpan. Tidak ada grant
  -- UPDATE, jadi nilai awal tetap walau sampel yang sama dikirim ulang.
  received_at       timestamptz not null default now(),
  soc_pct           smallint not null
                    check (soc_pct between 0 and 100),
  -- Rentang kewajaran fisik. Untuk double precision, NaN dianggap lebih
  -- besar dari semua angka di PostgreSQL, sehingga NaN dan Infinity
  -- ikut tertolak oleh BETWEEN.
  pack_voltage_v    double precision not null
                    check (pack_voltage_v between 0 and 150),
  pack_current_a    double precision not null
                    check (pack_current_a between -1000 and 1000),
  mos_temperature_c double precision not null
                    check (mos_temperature_c between -50 and 150),
  primary key (device_id, sample_id)
);

create index battery_readings_device_measured_idx
  on public.battery_readings (device_id, measured_at desc);

comment on table public.battery_readings is
  'Telemetri BMS. PK (device_id, sample_id) dipakai untuk deduplikasi Prefer: resolution=ignore-duplicates.';
comment on column public.battery_readings.pack_current_a is
  'Ampere. Positif = pengisian, negatif = pelepasan (battery.packCurrent).';
comment on column public.battery_readings.mos_temperature_c is
  'Suhu MOS (battery.mosTemperature), derajat Celsius.';

-- ---------------------------------------------------------------------
-- 4. Grant — cabut grant bawaan yang lebih luas, lalu beri seperlunya
--    (Supabase memberi ALL ke anon/authenticated/service_role secara
--    default pada tabel baru di schema public).
-- ---------------------------------------------------------------------
revoke all on table public.devices, public.device_access, public.battery_readings
  from anon, authenticated, service_role;

-- Dashboard (sesi login, publishable key): baca saja.
grant select on table public.devices, public.device_access, public.battery_readings
  to authenticated;

-- Node-RED (secret key -> service_role): simpan sampel + baca untuk
-- pemeriksaan. Tanpa UPDATE/DELETE agar received_at awal tidak berubah.
grant select, insert on table public.battery_readings to service_role;
grant select on table public.devices, public.device_access to service_role;

-- ---------------------------------------------------------------------
-- 5. Row Level Security
-- ---------------------------------------------------------------------
alter table public.devices          enable row level security;
alter table public.device_access    enable row level security;
alter table public.battery_readings enable row level security;

create policy "device_access: baca baris milik sendiri"
  on public.device_access
  for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy "devices: baca perangkat yang diizinkan"
  on public.devices
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.device_access da
      where da.device_id = devices.device_id
        and da.user_id = (select auth.uid())
    )
  );

create policy "battery_readings: baca perangkat yang diizinkan"
  on public.battery_readings
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.device_access da
      where da.device_id = battery_readings.device_id
        and da.user_id = (select auth.uid())
    )
  );

-- Tidak ada kebijakan INSERT/UPDATE/DELETE untuk authenticated: selain
-- grant-nya tidak ada, RLS juga menolak penulisan secara default.
-- service_role memiliki atribut BYPASSRLS sehingga tidak memerlukan
-- kebijakan; aksesnya dibatasi oleh grant di atas.

commit;
