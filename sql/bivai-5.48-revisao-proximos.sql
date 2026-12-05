-- Invalidate only temporary availability cells, never trips or profiles.
create or replace function express_internal.nearby_profile_changed() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if (old.data->>'online') is distinct from (new.data->>'online')
 or (old.data->>'role') is distinct from (new.data->>'role')
 or (old.data->>'vehicleType') is distinct from (new.data->>'vehicleType') then
   delete from express_internal.nearby_driver_cells where driver_id=new.id;
 end if;
 return new;
end $$;
revoke all on function express_internal.nearby_profile_changed() from public,anon,authenticated;
create trigger express_nearby_profile_changed after update of data on public.express_profiles
for each row execute function express_internal.nearby_profile_changed();
create or replace function express_internal.nearby_trip_changed() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if old.state is distinct from new.state or old.driver_id is distinct from new.driver_id then
   if old.driver_id is not null then delete from express_internal.nearby_driver_cells where driver_id=old.driver_id; end if;
   if new.driver_id is not null and new.driver_id is distinct from old.driver_id then delete from express_internal.nearby_driver_cells where driver_id=new.driver_id; end if;
 end if;
 return new;
end $$;
revoke all on function express_internal.nearby_trip_changed() from public,anon,authenticated;
create trigger express_nearby_trip_changed after update of state,driver_id on public.express_deliveries
for each row execute function express_internal.nearby_trip_changed();
create index if not exists express_nearby_active_driver_idx on public.express_deliveries(driver_id) where state in ('accepted','picked');
