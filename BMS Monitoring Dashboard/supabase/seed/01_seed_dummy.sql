-- =====================================================================
-- Seed dummy Tahap 1 — boleh dijalankan berulang kali.
--
-- Sebelum menjalankan:
--   1. Supabase Dashboard -> Authentication -> Users -> Add user
--      buat dua akun uji (centang "Auto Confirm User").
--   2. Salin kolom "UID" kedua akun.
--   3. Ganti dua nilai placeholder di bawah, lalu Run di SQL Editor.
--
-- Hasil:
--   - perangkat bms-test (uji) dan bms-01 (fisik) terdaftar
--   - akun pertama diberi akses ke bms-test dan bms-01
--   - akun kedua dipastikan tidak punya akses apa pun
--   - 20 sampel dummy bms-test bernama seed-000 .. seed-019, tersebar
--     dalam 57 menit terakhir; sampel terbaru = now()
-- =====================================================================

do $$
declare
  -- >>> GANTI DUA NILAI INI <<<
  v_user_allowed_text text := 'GANTI_DENGAN_UUID_AKUN_PERTAMA';
  v_user_denied_text  text := 'GANTI_DENGAN_UUID_AKUN_KEDUA';

  v_uuid_pattern constant text :=
    '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_user_allowed uuid;
  v_user_denied  uuid;
begin
  if v_user_allowed_text !~ v_uuid_pattern or v_user_denied_text !~ v_uuid_pattern then
    raise exception 'Isi dulu dua UUID akun uji di baris "GANTI DUA NILAI INI".';
  end if;
  v_user_allowed := v_user_allowed_text::uuid;
  v_user_denied  := v_user_denied_text::uuid;

  if v_user_allowed = v_user_denied then
    raise exception 'UUID akun pertama dan kedua harus berbeda.';
  end if;
  if not exists (select 1 from auth.users where id = v_user_allowed) then
    raise exception 'Akun pertama (%) tidak ada di auth.users.', v_user_allowed;
  end if;
  if not exists (select 1 from auth.users where id = v_user_denied) then
    raise exception 'Akun kedua (%) tidak ada di auth.users.', v_user_denied;
  end if;

  -- Perangkat
  insert into public.devices (device_id, display_name) values
    ('bms-test', 'BMS uji (data dummy)'),
    ('bms-01',   'JK-BD6A24S10P')
  on conflict (device_id) do update set display_name = excluded.display_name;

  -- Akses: akun pertama saja
  insert into public.device_access (device_id, user_id) values
    ('bms-test', v_user_allowed),
    ('bms-01',   v_user_allowed)
  on conflict do nothing;

  delete from public.device_access where user_id = v_user_denied;

  -- Sampel dummy: hapus seed lama, buat 20 baris baru relatif ke now()
  delete from public.battery_readings
  where device_id = 'bms-test' and sample_id like 'seed-%';

  insert into public.battery_readings (
    device_id, sample_id, schema_version, measured_at, received_at,
    soc_pct, pack_voltage_v, pack_current_a, mos_temperature_c
  )
  select
    'bms-test',
    'seed-' || lpad(i::text, 3, '0'),
    1,
    now() - make_interval(mins => (19 - i) * 3),
    now() - make_interval(mins => (19 - i) * 3) + interval '1 second',
    80 - (i / 2),                                         -- 80 % -> 71 %
    round((52.10 - i * 0.025 + 0.04 * sin(i))::numeric, 2)::double precision,
    round((-4.25 - 0.6 * sin(i * 0.7))::numeric, 2)::double precision,
    round((31.0 + i * 0.12 + 0.3 * cos(i))::numeric, 1)::double precision
  from generate_series(0, 19) as g(i);

  raise notice 'Seed selesai: akses bms-test/bms-01 -> %, tanpa akses -> %, 20 sampel seed-*',
    v_user_allowed, v_user_denied;
end
$$;

-- Ringkasan untuk dicek setelah Run
select d.device_id,
       d.display_name,
       (select count(*) from public.device_access a where a.device_id = d.device_id) as jumlah_akun,
       (select string_agg(u.email, ', ' order by u.email)
          from public.device_access a join auth.users u on u.id = a.user_id
          where a.device_id = d.device_id) as email_berakses,
       (select count(*) from public.battery_readings r where r.device_id = d.device_id) as jumlah_sampel,
       (select max(measured_at) from public.battery_readings r where r.device_id = d.device_id) as sampel_terbaru
from public.devices d
order by d.device_id;
