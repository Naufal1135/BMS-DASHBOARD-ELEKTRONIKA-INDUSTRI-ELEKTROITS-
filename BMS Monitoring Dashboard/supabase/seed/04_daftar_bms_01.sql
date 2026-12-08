begin;

insert into public.devices (device_id, display_name)
values ('bms-01', 'JK BMS')
on conflict (device_id) do nothing;

insert into public.device_access (device_id, user_id)
select 'bms-01', user_id
from public.device_access
where device_id = 'bms-test'
on conflict (device_id, user_id) do nothing;

commit;
