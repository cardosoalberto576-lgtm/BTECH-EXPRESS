create table express_internal.nearby_driver_cells (
 driver_id uuid primary key references public.express_drivers(id) on delete cascade,
 lat_cell integer not null check(lat_cell between -200 and 500),
 lng_cell integer not null check(lng_cell between -5500 and -4900),
 updated_at timestamptz not null default now()
);
alter table express_internal.nearby_driver_cells enable row level security;
revoke all on express_internal.nearby_driver_cells from public, anon, authenticated;
create index nearby_driver_cells_fresh_idx on express_internal.nearby_driver_cells(updated_at);
create or replace function public.express_nearby_publish(p_lat_cell integer,p_lng_cell integer) returns boolean
language plpgsql security definer set search_path='' as $$
declare v_id uuid:=auth.uid();
begin
 if v_id is null then raise exception 'Entre na conta'; end if;
 if p_lat_cell is null or p_lng_cell is null or p_lat_cell not between -200 and 500 or p_lng_cell not between -5500 and -4900 then return false; end if;
 if not exists(select 1 from public.express_drivers a join public.express_profiles p on p.id=a.id where a.id=v_id and p.data->>'role'='motorista' and p.data->>'online'='true' and p.data->>'vehicleType' in ('carro','moto')) or exists(select 1 from public.express_deliveries d where d.driver_id=v_id and d.state in ('accepted','picked')) then
 delete from express_internal.nearby_driver_cells where driver_id=v_id; return false; end if;
 insert into express_internal.nearby_driver_cells(driver_id,lat_cell,lng_cell) values(v_id,p_lat_cell,p_lng_cell)
 on conflict(driver_id) do update set lat_cell=excluded.lat_cell,lng_cell=excluded.lng_cell,updated_at=now()
 where express_internal.nearby_driver_cells.updated_at<now()-interval '10 seconds';
 return true;
end $$;
create or replace function public.express_nearby_clear() returns void language plpgsql security definer set search_path='' as $$
begin if auth.uid() is null then raise exception 'Entre na conta'; end if; delete from express_internal.nearby_driver_cells where driver_id=auth.uid(); end $$;
create or replace function public.express_nearby_cells(p_lat_cell integer,p_lng_cell integer)
returns table(lat_cell integer,lng_cell integer,vehicle text,total bigint)
language sql stable security definer set search_path='' as $$
 select n.lat_cell,n.lng_cell,p.data->>'vehicleType',count(*)
 from express_internal.nearby_driver_cells n join public.express_drivers a on a.id=n.driver_id join public.express_profiles p on p.id=n.driver_id
 join public.express_presence h on h.id=n.driver_id
 where auth.uid() is not null and p_lat_cell between -200 and 500 and p_lng_cell between -5500 and -4900
 and n.driver_id<>auth.uid() and n.updated_at>now()-interval '75 seconds' and h.seen_at>now()-interval '2 minutes'
 and p.data->>'role'='motorista' and p.data->>'online'='true' and p.data->>'vehicleType' in ('carro','moto')
 and abs(n.lat_cell-p_lat_cell)<=8 and abs(n.lng_cell-p_lng_cell)<=8
 and not exists(select 1 from public.express_deliveries d where d.driver_id=n.driver_id and d.state in ('accepted','picked'))
 group by n.lat_cell,n.lng_cell,p.data->>'vehicleType'
 order by (n.lat_cell-p_lat_cell)^2+(n.lng_cell-p_lng_cell)^2
 limit 50
$$;
revoke all on function public.express_nearby_publish(integer,integer), public.express_nearby_clear(),public.express_nearby_cells(integer,integer) from public,anon,authenticated;
grant execute on function public.express_nearby_publish(integer,integer),public.express_nearby_clear(),public.express_nearby_cells(integer,integer) to authenticated;
