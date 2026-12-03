-- Execute em um projeto Supabase novo. Não use service_role no aplicativo.
create table if not exists public.express_profiles(id uuid primary key references auth.users on delete cascade,data jsonb not null);
create table if not exists public.express_admins(id uuid primary key references auth.users on delete cascade);
create table if not exists public.express_suppliers(id text primary key check(id ~ '^[A-Za-z0-9_-]{1,80}$'),owner_id uuid not null references auth.users,data jsonb not null,created_at timestamptz default now());
create table if not exists public.express_routes(id text primary key check(id ~ '^[A-Za-z0-9_-]{1,80}$'),owner_id uuid not null references auth.users,data jsonb not null,created_at timestamptz default now());
create table if not exists public.express_deliveries(id text primary key check(id ~ '^[A-Za-z0-9_-]{1,80}$'),owner_id uuid not null references auth.users,data jsonb not null,state text not null check(state in ('open','external','accepted','picked','delivered','cancelled')),driver_id uuid references auth.users,driver_name text,driver_phone text,created_at timestamptz default now());
alter table public.express_profiles enable row level security;
alter table public.express_admins enable row level security;
alter table public.express_suppliers enable row level security;
alter table public.express_routes enable row level security;
alter table public.express_deliveries enable row level security;
create policy profile_own on public.express_profiles for all to authenticated using(id=auth.uid()) with check(id=auth.uid() and data->>'role' in ('assistencia','motorista'));
create policy admin_read on public.express_admins for select to authenticated using(id=auth.uid());
create policy suppliers_read on public.express_suppliers for select to authenticated using(true);
create policy suppliers_admin on public.express_suppliers for all to authenticated using(exists(select 1 from public.express_admins where id=auth.uid())) with check(exists(select 1 from public.express_admins where id=auth.uid()));
create policy routes_read on public.express_routes for select to authenticated using(true);
create policy routes_insert on public.express_routes for insert to authenticated with check(owner_id=auth.uid() and exists(select 1 from public.express_profiles where id=auth.uid() and data->>'role'='motorista'));
create policy routes_delete on public.express_routes for delete to authenticated using(owner_id=auth.uid());
create policy delivery_read on public.express_deliveries for select to authenticated using(owner_id=auth.uid() or driver_id=auth.uid() or (state='open' and (coalesce(data->>'routeId','')='' or exists(select 1 from public.express_routes r where r.id=express_deliveries.data->>'routeId' and r.owner_id=auth.uid())) and exists(select 1 from public.express_profiles where id=auth.uid() and data->>'role'='motorista')));
create policy delivery_insert on public.express_deliveries for insert to authenticated with check(owner_id=auth.uid() and driver_id is null and ((state='open' and data->>'type' in ('moto','lotacao')) or (state='external' and data->>'type'='uber')));
create policy delivery_route_valid on public.express_deliveries as restrictive for insert to authenticated with check (coalesce(data->>'routeId','')='' or (data->>'type'='lotacao' and exists(select 1 from public.express_routes r where r.id=express_deliveries.data->>'routeId' and r.owner_id<>auth.uid())));
create or replace function public.express_claim(p_id text) returns void language plpgsql security definer set search_path=public as $$
declare pname text; pphone text;
begin
select data->>'name',data->>'phone' into pname,pphone from public.express_profiles where id=auth.uid() and data->>'role'='motorista';
if coalesce(pname,'')='' then raise exception 'Perfil de motorista necessário'; end if;
update public.express_deliveries set state='accepted',driver_id=auth.uid(),driver_name=pname,driver_phone=pphone where id=p_id and state='open' and owner_id<>auth.uid() and (coalesce(data->>'routeId','')='' or exists(select 1 from public.express_routes r where r.id=express_deliveries.data->>'routeId' and r.owner_id=auth.uid()));
if not found then raise exception 'Corrida indisponível'; end if;
end;$$;
create or replace function public.express_advance(p_id text,p_state text) returns void language plpgsql security definer set search_path=public as $$
begin
update public.express_deliveries set state=p_state where id=p_id and ((state='accepted' and p_state='picked' and driver_id=auth.uid()) or (state in ('picked','external') and p_state='delivered' and owner_id=auth.uid()) or (state in ('open','external') and p_state='cancelled' and owner_id=auth.uid()));
if not found then raise exception 'Mudança de status não autorizada'; end if;
end;$$;
revoke all on function public.express_claim(text) from public,anon;
revoke all on function public.express_advance(text,text) from public,anon;
grant execute on function public.express_claim(text) to authenticated;
grant execute on function public.express_advance(text,text) to authenticated;
grant select,insert,update on public.express_profiles to authenticated;
grant select on public.express_admins to authenticated;
grant select,insert,update,delete on public.express_suppliers to authenticated;
grant select,insert,delete on public.express_routes to authenticated;
grant select,insert on public.express_deliveries to authenticated;
-- Após criar sua conta, substitua o e-mail:
-- insert into public.express_admins(id) select id from auth.users where email='seu-email@exemplo.com';
