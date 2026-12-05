-- BIVAI 5.51: lock registered vehicle type and disable new external deliveries.
-- Existing profiles and delivery histories are untouched.
create function express_internal.bivai_lock_vehicle_type() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if old.data->>'vehicleType' in ('carro','moto')
     and new.data->>'vehicleType' is distinct from old.data->>'vehicleType'
     and not (current_user in ('postgres','supabase_admin') and auth.uid() is null) then
    raise exception 'Tipo de veículo fixo. Procure a administração.' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger bivai_lock_vehicle_type before update on public.express_profiles
for each row execute function express_internal.bivai_lock_vehicle_type();
create function express_internal.bivai_no_external_delivery() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.data->>'type' = 'uber' or new.state = 'external' then
    raise exception 'Selecione Motoboy ou Lotação.' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger bivai_no_external_delivery before insert on public.express_deliveries
for each row execute function express_internal.bivai_no_external_delivery();
