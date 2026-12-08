-- =====================================================================
-- Uji akses RLS & grant — jalankan di Supabase SQL Editor SETELAH
-- migrasi dan 01_seed_dummy.sql.
--
-- Skrip menyimulasikan tiap peran (anon, akun pertama, akun kedua,
-- service_role) dengan SET ROLE + klaim JWT, persis seperti yang
-- dilakukan Data API. Semua percobaan tulis dibatalkan di dalam
-- subtransaksi, jadi skrip ini tidak mengubah data.
--
-- Ganti dua UUID di CTE "param" (paling bawah), lalu Run.
-- Hasil: satu tabel; setiap baris harus lulus = true.
-- =====================================================================

-- Menghitung baris yang bisa dibaca sebuah peran. Hasil: 'OK:<n>' / 'ERR:<sqlstate>'
create or replace function pg_temp.uji_baca(p_role text, p_sub text, p_sql text)
returns text
language plpgsql
as $f$
declare
  n bigint;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_sub, 'role', p_role)::text, true);
  execute format('set local role %I', p_role);
  execute 'select count(*) from (' || p_sql || ') s' into n;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return 'OK:' || n;
exception when others then
  return 'ERR:' || sqlstate;
end
$f$;

-- Menjalankan perintah tulis lalu SELALU membatalkannya.
-- Hasil: 'OK:<baris terpengaruh>' / 'ERR:<sqlstate>'
create or replace function pg_temp.uji_tulis(p_role text, p_sub text, p_sql text)
returns text
language plpgsql
as $f$
declare
  n bigint;
begin
  begin
    perform set_config('request.jwt.claims',
      json_build_object('sub', p_sub, 'role', p_role)::text, true);
    execute format('set local role %I', p_role);
    execute p_sql;
    get diagnostics n = row_count;
    raise exception using errcode = 'P0001', message = 'UJI_ROLLBACK:' || n;
  exception when others then
    if sqlerrm like 'UJI_ROLLBACK:%' then
      return 'OK:' || substr(sqlerrm, 14);
    end if;
    return 'ERR:' || sqlstate;
  end;
end
$f$;

with param as (
  select
    'GANTI_DENGAN_UUID_AKUN_PERTAMA'::text as akun1,   -- diberi akses
    'GANTI_DENGAN_UUID_AKUN_KEDUA'::text   as akun2    -- tanpa akses
),
cek_param as (
  select akun1, akun2,
         akun1 ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     and akun2 ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' as valid
  from param
),
ins as (
  select $q$insert into public.battery_readings
           (device_id, sample_id, schema_version, measured_at, soc_pct,
            pack_voltage_v, pack_current_a, mos_temperature_c)
         values ('bms-test', 'test-rls-001', 1, now(), 50, 51.0, -1.0, 30.0)$q$ as sql
),
kasus (no, skenario, harapan, hasil) as (
  select 0, 'Placeholder UUID sudah diisi', 'valid',
         case when valid then 'valid' else 'BELUM DIISI' end
  from cek_param
  union all
  -- ---------- tanpa login (anon / publishable key) ----------
  select 1, 'Tanpa login: baca battery_readings', 'ditolak_atau_0',
         pg_temp.uji_baca('anon', null, 'select * from public.battery_readings')
  union all
  select 2, 'Tanpa login: baca devices', 'ditolak_atau_0',
         pg_temp.uji_baca('anon', null, 'select * from public.devices')
  union all
  select 3, 'Tanpa login: tulis battery_readings', 'ditolak',
         pg_temp.uji_tulis('anon', null, (select sql from ins))
  union all
  -- ---------- akun pertama (punya akses) ----------
  select 4, 'Akun 1: melihat perangkat bms-test', 'OK:1',
         pg_temp.uji_baca('authenticated', akun1,
           $q$select * from public.devices where device_id = 'bms-test'$q$)
  from cek_param where valid
  union all
  select 5, 'Akun 1: membaca sampel bms-test', 'min_1',
         pg_temp.uji_baca('authenticated', akun1,
           $q$select * from public.battery_readings where device_id = 'bms-test'$q$)
  from cek_param where valid
  union all
  select 6, 'Akun 1: tidak melihat baris device_access akun lain', 'OK:0',
         pg_temp.uji_baca('authenticated', akun1,
           'select * from public.device_access where user_id <> auth.uid()')
  from cek_param where valid
  union all
  select 7, 'Akun 1 (sesi dashboard): INSERT telemetri', 'ditolak',
         pg_temp.uji_tulis('authenticated', akun1, (select sql from ins))
  from cek_param where valid
  union all
  select 8, 'Akun 1 (sesi dashboard): UPDATE telemetri', 'ditolak',
         pg_temp.uji_tulis('authenticated', akun1,
           $q$update public.battery_readings set soc_pct = 1 where device_id = 'bms-test'$q$)
  from cek_param where valid
  union all
  select 9, 'Akun 1 (sesi dashboard): DELETE telemetri', 'ditolak',
         pg_temp.uji_tulis('authenticated', akun1,
           $q$delete from public.battery_readings where device_id = 'bms-test'$q$)
  from cek_param where valid
  union all
  -- ---------- akun kedua (tanpa akses) ----------
  select 10, 'Akun 2: baca devices', 'OK:0',
         pg_temp.uji_baca('authenticated', akun2, 'select * from public.devices')
  from cek_param where valid
  union all
  select 11, 'Akun 2: baca battery_readings', 'OK:0',
         pg_temp.uji_baca('authenticated', akun2, 'select * from public.battery_readings')
  from cek_param where valid
  union all
  select 12, 'Akun 2: baca device_access', 'OK:0',
         pg_temp.uji_baca('authenticated', akun2, 'select * from public.device_access')
  from cek_param where valid
  union all
  select 13, 'Akun 2: INSERT telemetri', 'ditolak',
         pg_temp.uji_tulis('authenticated', akun2, (select sql from ins))
  from cek_param where valid
  union all
  -- ---------- service_role (Node-RED, secret key) ----------
  select 14, 'service_role: INSERT sampel baru', 'OK:1',
         pg_temp.uji_tulis('service_role', null, (select sql from ins))
  union all
  select 15, 'service_role: kirim ulang seed-000 (ignore duplicates)', 'OK:0',
         pg_temp.uji_tulis('service_role', null,
           $q$insert into public.battery_readings
                (device_id, sample_id, schema_version, measured_at, soc_pct,
                 pack_voltage_v, pack_current_a, mos_temperature_c)
              values ('bms-test', 'seed-000', 1, now(), 10, 40.0, 0, 20.0)
              on conflict (device_id, sample_id) do nothing$q$)
  union all
  select 16, 'service_role: UPDATE (received_at awal harus terjaga)', 'ditolak',
         pg_temp.uji_tulis('service_role', null,
           $q$update public.battery_readings set received_at = now() where device_id = 'bms-test'$q$)
  union all
  select 17, 'Constraint: SOC 101 ditolak', 'ERR:23514',
         pg_temp.uji_tulis('service_role', null,
           replace((select sql from ins), ', 50, 51.0', ', 101, 51.0'))
  union all
  select 18, 'Constraint: schema_version 2 ditolak', 'ERR:23514',
         pg_temp.uji_tulis('service_role', null,
           replace((select sql from ins), $q$'test-rls-001', 1,$q$, $q$'test-rls-001', 2,$q$))
  union all
  select 19, 'Foreign key: perangkat belum terdaftar ditolak', 'ERR:23503',
         pg_temp.uji_tulis('service_role', null,
           replace((select sql from ins), $q$('bms-test'$q$, $q$('bms-tidak-ada'$q$))
)
select no, skenario, harapan, hasil,
       case harapan
         when 'ditolak'        then hasil = 'ERR:42501'
         when 'ditolak_atau_0' then hasil in ('ERR:42501', 'OK:0')
         when 'min_1'          then hasil like 'OK:%' and substr(hasil, 4)::bigint >= 1
         else hasil = harapan
       end as lulus
from kasus
order by no;
