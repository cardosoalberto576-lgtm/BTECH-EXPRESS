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

-- BIVAI — esquema legado 3.0: execute depois do schema original (ou use schema.sql completo em projeto novo).
begin;
create table if not exists public.express_drivers(id uuid primary key references auth.users on delete cascade,approved_at timestamptz not null default now());
create table if not exists public.express_private(id text primary key references public.express_deliveries(id) on delete cascade,data jsonb not null);
alter table public.express_deliveries add column if not exists driver_vehicle text;
alter table public.express_deliveries add column if not exists driver_plate text;
alter table public.express_drivers enable row level security;
alter table public.express_private enable row level security;
drop policy if exists profile_own on public.express_profiles;
create policy profile_own on public.express_profiles for all to authenticated using(id=auth.uid()) with check(id=auth.uid() and data->>'role' in ('assistencia','motorista','passageiro'));
drop policy if exists admin_driver_profiles on public.express_profiles;
create policy admin_driver_profiles on public.express_profiles for select to authenticated using(data->>'role'='motorista' and exists(select 1 from public.express_admins where id=auth.uid()));
drop policy if exists driver_self_read on public.express_drivers;
create policy driver_self_read on public.express_drivers for select to authenticated using(id=auth.uid());
drop policy if exists driver_admin on public.express_drivers;
create policy driver_admin on public.express_drivers for all to authenticated using(exists(select 1 from public.express_admins where id=auth.uid())) with check(exists(select 1 from public.express_admins where id=auth.uid()) and exists(select 1 from public.express_profiles p where p.id=express_drivers.id and p.data->>'role'='motorista'));
drop policy if exists private_read on public.express_private;
create policy private_read on public.express_private for select to authenticated using(exists(select 1 from public.express_deliveries d where d.id=express_private.id and (d.owner_id=auth.uid() or (d.driver_id=auth.uid() and d.state in ('accepted','picked')))));
drop policy if exists delivery_read on public.express_deliveries;
create policy delivery_read on public.express_deliveries for select to authenticated using(owner_id=auth.uid() or driver_id=auth.uid() or (state='open' and (coalesce(data->>'kind','piece')<>'passenger' or exists(select 1 from public.express_drivers where id=auth.uid())) and (coalesce(data->>'routeId','')='' or exists(select 1 from public.express_routes r where r.id=express_deliveries.data->>'routeId' and r.owner_id=auth.uid())) and exists(select 1 from public.express_profiles where id=auth.uid() and data->>'role'='motorista')));
drop policy if exists delivery_insert on public.express_deliveries;
drop policy if exists delivery_route_valid on public.express_deliveries;
revoke insert,update,delete on public.express_deliveries from public,anon,authenticated;
drop policy if exists routes_insert on public.express_routes;
create policy routes_insert on public.express_routes for insert to authenticated with check(owner_id=auth.uid() and exists(select 1 from public.express_profiles where id=auth.uid() and data->>'role'='motorista') and (coalesce((data->>'seats')::integer,0)=0 or (coalesce((data->>'seats')::integer,0) between 1 and 20 and exists(select 1 from public.express_drivers where id=auth.uid()))));
-- Migra detalhes de pedidos v2 para a tabela privada, inclusive endereços.
insert into public.express_private(id,data)
select id,jsonb_build_object('pickup',data->>'pickup','dropoff',data->>'dropoff','note',data->>'note','part',data->>'part','owner',data->>'owner','contact',data->>'contact') from public.express_deliveries where data ? 'pickup' on conflict(id) do nothing;
update public.express_deliveries set data=data-ARRAY['pickup','dropoff','note','part','owner','contact','lat','lng','accuracy']::text[];
create or replace function public.express_create_request(p_id text,p_data jsonb) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype;
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select data into pr from public.express_profiles where id=auth.uid();
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Complete seu perfil'; end if;
if k is null or k not in ('passenger','parcel','piece') or t is null or (k='passenger' and (t not in ('carro','lotacao') or seats not between 1 and 8)) or (k<>'passenger' and t not in ('moto','lotacao','uber')) then raise exception 'Modalidade inválida'; end if;
if fee<0 or fee>10000 then raise exception 'Valor inválido'; end if;
if length(trim(coalesce(p_data->>'fromCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'toCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'dropoff',''))) not between 1 and 240 or length(coalesce(p_data->>'pickup',''))>240 or length(coalesce(p_data->>'note',''))>500 then raise exception 'Endereço ou observação inválida'; end if;
if (lat='' and lng<>'') or (lng='' and lat<>'') then raise exception 'GPS inválido'; end if;
if lat<>'' and (lat !~ '^-?[0-9]+(\.[0-9]+)?$' or lng !~ '^-?[0-9]+(\.[0-9]+)?$' or abs(lat::numeric)>90 or abs(lng::numeric)>180) then raise exception 'GPS inválido'; end if;
if lat='' and trim(coalesce(p_data->>'pickup',''))='' then raise exception 'Informe um endereço ou GPS'; end if;
if k<>'passenger' and length(trim(coalesce(p_data->>'part',''))) not between 1 and 160 then raise exception 'Descreva a encomenda'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid;
if not found or r.owner_id=auth.uid() or t<>'lotacao' then raise exception 'Viagem indisponível'; end if;
if k='passenger' and (coalesce((r.data->>'seats')::integer,0)<seats or not exists(select 1 from public.express_drivers where id=r.owner_id)) then raise exception 'Vagas ou motorista indisponíveis'; end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now()),case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$$;
create or replace function public.express_claim(p_id text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare pr jsonb; d public.express_deliveries%rowtype; r public.express_routes%rowtype; reserved integer; rid text;
begin
select data into pr from public.express_profiles where id=auth.uid() and data->>'role'='motorista';
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Perfil de motorista necessário'; end if;
select * into d from public.express_deliveries where id=p_id and state='open' and owner_id<>auth.uid() for update;
if not found then raise exception 'Corrida indisponível'; end if;
rid:=coalesce(d.data->>'routeId','');
if d.data->>'kind'='passenger' and not exists(select 1 from public.express_drivers where id=auth.uid()) then raise exception 'Motorista ainda não aprovado'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid and owner_id=auth.uid() for update;
if not found then raise exception 'Viagem não disponível para este motorista'; end if;
if d.data->>'kind'='passenger' then
select coalesce(sum((data->>'seats')::integer),0) into reserved from public.express_deliveries where data->>'routeId'=rid and data->>'kind'='passenger' and state in ('accepted','picked','delivered');
if reserved+(d.data->>'seats')::integer>coalesce((r.data->>'seats')::integer,0) then raise exception 'Não há vagas suficientes'; end if;
end if;
end if;
update public.express_deliveries set state='accepted',driver_id=auth.uid(),driver_name=pr->>'name',driver_phone=pr->>'phone',driver_vehicle=pr->>'vehicle',driver_plate=pr->>'plate' where id=p_id;
end;$$;
create or replace function public.express_advance(p_id text,p_state text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
update public.express_deliveries set state=p_state where id=p_id and ((state='accepted' and p_state='picked' and driver_id=auth.uid()) or (state in ('picked','external') and p_state='delivered' and owner_id=auth.uid()) or (state in ('open','external','accepted') and p_state='cancelled' and owner_id=auth.uid()));
if not found then raise exception 'Mudança de status não autorizada'; end if;
end;$$;
revoke all on function public.express_create_request(text,jsonb) from public,anon;
revoke all on function public.express_claim(text) from public,anon;
revoke all on function public.express_advance(text,text) from public,anon;
grant execute on function public.express_create_request(text,jsonb) to authenticated;
grant execute on function public.express_claim(text) to authenticated;
grant execute on function public.express_advance(text,text) to authenticated;
revoke all on public.express_private from public,anon,authenticated;
grant select on public.express_private to authenticated;
grant select,insert,delete on public.express_drivers to authenticated;
commit;

-- 3.2: taxa de plataforma de R$ 2 por nova solicitação de passageiros.
-- Não executa Pix, não confirma transações automaticamente. Execute após 3.0.
begin;
create table if not exists public.express_trip_fees(
 request_id text primary key references public.express_deliveries(id) on delete restrict,
 owner_id uuid not null references auth.users,
 amount_cents integer not null default 200 check(amount_cents=200),
 status text not null default 'pending' check(status in ('pending','paid','waived','refund_due','refunded')),
 from_city text,to_city text,created_at timestamptz not null default now(),
 payment_reference text unique,refund_reference text unique,paid_at timestamptz,refunded_at timestamptz,recorded_by uuid references auth.users
);
create table if not exists public.express_fee_settings(id integer primary key check(id=1),pix_key text not null default '' check(length(pix_key)<=120),payee text not null default '' check(length(payee)<=100));
alter table public.express_trip_fees enable row level security;
alter table public.express_fee_settings enable row level security;
drop policy if exists trip_fee_read on public.express_trip_fees;
create policy trip_fee_read on public.express_trip_fees for select to authenticated using(owner_id=auth.uid() or exists(select 1 from public.express_admins where id=auth.uid()));
drop policy if exists fee_settings_read on public.express_fee_settings;
create policy fee_settings_read on public.express_fee_settings for select to authenticated using(true);
drop policy if exists fee_settings_admin on public.express_fee_settings;
create policy fee_settings_admin on public.express_fee_settings for all to authenticated using(exists(select 1 from public.express_admins where id=auth.uid())) with check(exists(select 1 from public.express_admins where id=auth.uid()));
revoke all on public.express_trip_fees from public,anon,authenticated;
grant select on public.express_trip_fees to authenticated;
revoke all on public.express_fee_settings from public,anon,authenticated;
grant select,insert,update on public.express_fee_settings to authenticated;
create or replace function public.express_fee_on_request() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if tg_op='INSERT' then
  if new.data->>'kind'='passenger' then
   insert into public.express_trip_fees(request_id,owner_id,from_city,to_city) values(new.id,new.owner_id,new.data->>'fromCity',new.data->>'toCity') on conflict(request_id) do nothing;
  end if;
 elsif new.state='cancelled' and old.state<>'cancelled' then
  update public.express_trip_fees set status=case when status='pending' then 'waived' when status='paid' then 'refund_due' else status end where request_id=new.id;
 end if;
 return new;
end;$$;
revoke all on function public.express_fee_on_request() from public,anon,authenticated;
drop trigger if exists express_fee_trigger on public.express_deliveries;
create trigger express_fee_trigger after insert or update of state on public.express_deliveries for each row execute function public.express_fee_on_request();
create or replace function public.express_fee_confirm(p_id text,p_status text,p_reference text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not exists(select 1 from public.express_admins where id=auth.uid()) then raise exception 'Acesso administrativo necessário'; end if;
 if p_reference is null or length(trim(p_reference)) not between 6 and 120 then raise exception 'Referência inválida'; end if;
 if p_status='paid' then
 update public.express_trip_fees set status='paid',payment_reference=trim(p_reference),paid_at=now(),recorded_by=auth.uid() where request_id=p_id and status='pending';
 elsif p_status='refunded' then
 update public.express_trip_fees set status='refunded',refund_reference=trim(p_reference),refunded_at=now(),recorded_by=auth.uid() where request_id=p_id and status='refund_due';
 else raise exception 'Status inválido';
 end if;
 if not found then raise exception 'Taxa não está no estado esperado'; end if;
end;$$;
revoke all on function public.express_fee_confirm(text,text,text) from public,anon;
grant execute on function public.express_fee_confirm(text,text,text) to authenticated;
commit;

-- 3.3: taxa de R$ 1,50 para novos pedidos e administrador único.
-- Aplicar depois da versão 3.2. Valores de pedidos anteriores não são alterados.
begin;
alter table public.express_trip_fees drop constraint if exists express_trip_fees_amount_cents_check;
alter table public.express_trip_fees add constraint express_trip_fees_amount_cents_check check(amount_cents in (150,200));
alter table public.express_trip_fees alter column amount_cents set default 150;
-- Se houver mais de um administrador existente, a migração falha sem excluir contas.
create unique index if not exists express_single_admin on public.express_admins ((1));
alter table public.express_admins enable row level security;
revoke all on public.express_admins from public,anon,authenticated;
grant select on public.express_admins to authenticated;
commit;
-- O proprietário do projeto Supabase deve vincular exclusivamente o UUID da conta
-- do titular, após confirmar seu e-mail no painel Authentication > Users.
-- Exemplo (substitua pelo UUID real; não execute com o exemplo):
-- insert into public.express_admins(id) values ('UUID_DA_CONTA_DO_TITULAR'::uuid);
-- Nunca conceda permissões administrativas por cadastro de cliente ou motorista.

-- 4.0: promoções, disponibilidade, avaliações, favoritos e denúncias.
begin;
alter table public.express_trip_fees drop constraint if exists express_trip_fees_amount_cents_check;
alter table public.express_trip_fees add constraint express_trip_fees_amount_cents_check check(amount_cents in (0,150,200));
create or replace function public.express_fee_on_request() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare n integer;
begin
 if tg_op='INSERT' then
  if new.data->>'kind'='passenger' then
   perform pg_advisory_xact_lock(hashtextextended(new.owner_id::text,0));
   select count(*) into n from public.express_trip_fees where owner_id=new.owner_id;
   insert into public.express_trip_fees(request_id,owner_id,amount_cents,status,from_city,to_city) values(new.id,new.owner_id,case when n<3 then 0 else 150 end,case when n<3 then 'waived' else 'pending' end,new.data->>'fromCity',new.data->>'toCity') on conflict(request_id) do nothing;
  end if;
 elsif new.state='cancelled' and old.state<>'cancelled' then
  update public.express_trip_fees set status=case when status='pending' then 'waived' when status='paid' then 'refund_due' else status end where request_id=new.id;
 end if;
 return new;
end;$$;
create or replace function public.express_promo_used() returns integer language sql stable security definer set search_path=public,pg_temp as $$ select count(*)::integer from public.express_trip_fees where owner_id=auth.uid() $$;
revoke all on function public.express_promo_used() from public,anon;
grant execute on function public.express_promo_used() to authenticated;
-- Bloqueia aceitação por motorista offline no banco, além da interface.
create or replace function public.express_driver_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if new.state='accepted' and old.state='open' then
  if not exists(select 1 from public.express_profiles p where p.id=new.driver_id and p.data->>'role'='motorista' and p.data->>'online'='true') then raise exception 'Motorista precisa estar online'; end if;
 end if;
 if new.state='delivered' and old.state<>'delivered' then new.data:=new.data||jsonb_build_object('completedAt',to_char(now() at time zone 'America/Belem','YYYY-MM-DD')); end if;
 return new;
end;$$;
drop trigger if exists express_driver_guard_trigger on public.express_deliveries;
create trigger express_driver_guard_trigger before update of state on public.express_deliveries for each row execute function public.express_driver_guard();
revoke all on function public.express_driver_guard() from public,anon,authenticated;
create or replace function public.express_arrive(p_id text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 update public.express_deliveries set data=data||'{"arrived":true}'::jsonb where id=p_id and driver_id=auth.uid() and state='accepted';
 if not found then raise exception 'Corrida não disponível'; end if;
end;$$;
create table if not exists public.express_reviews(request_id text primary key references public.express_deliveries(id),owner_id uuid not null references auth.users,driver_id uuid not null references auth.users,stars integer not null check(stars between 1 and 5),created_at timestamptz default now());
create table if not exists public.express_favorite_drivers(owner_id uuid not null references auth.users,driver_id uuid not null references auth.users,driver_name text not null,primary key(owner_id,driver_id));
create table if not exists public.express_reports(id uuid primary key default gen_random_uuid(),request_id text not null references public.express_deliveries(id),reporter_id uuid not null references auth.users,reason text not null check(length(reason) between 10 and 500),status text not null default 'open' check(status in ('open','reviewed')),created_at timestamptz default now(),unique(request_id,reporter_id));
alter table public.express_reviews enable row level security;
alter table public.express_favorite_drivers enable row level security;
alter table public.express_reports enable row level security;
create policy reviews_read on public.express_reviews for select to authenticated using(owner_id=auth.uid() or driver_id=auth.uid() or exists(select 1 from public.express_admins where id=auth.uid()));
create policy favorites_read on public.express_favorite_drivers for select to authenticated using(owner_id=auth.uid());
create policy reports_read on public.express_reports for select to authenticated using(reporter_id=auth.uid() or exists(select 1 from public.express_admins where id=auth.uid()));
revoke all on public.express_reviews,public.express_favorite_drivers,public.express_reports from public,anon,authenticated;
grant select on public.express_reviews,public.express_favorite_drivers,public.express_reports to authenticated;
create or replace function public.express_review(p_id text,p_stars integer) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 insert into public.express_reviews(request_id,owner_id,driver_id,stars) select id,owner_id,driver_id,p_stars from public.express_deliveries where id=p_id and owner_id=auth.uid() and state='delivered' and driver_id is not null and data->>'kind'='passenger' on conflict(request_id) do update set stars=excluded.stars;
 if not found then raise exception 'Viagem não disponível para avaliação'; end if;
end;$$;
create or replace function public.express_favorite_driver(p_id text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 insert into public.express_favorite_drivers(owner_id,driver_id,driver_name) select owner_id,driver_id,coalesce(driver_name,'Motorista') from public.express_deliveries where id=p_id and owner_id=auth.uid() and state='delivered' and driver_id is not null on conflict(owner_id,driver_id) do update set driver_name=excluded.driver_name;
 if not found then raise exception 'Viagem não disponível'; end if;
end;$$;
create or replace function public.express_report(p_id text,p_reason text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 insert into public.express_reports(request_id,reporter_id,reason) select id,auth.uid(),trim(p_reason) from public.express_deliveries where id=p_id and driver_id is not null and (owner_id=auth.uid() or driver_id=auth.uid()) on conflict(request_id,reporter_id) do nothing;
 if not found then raise exception 'Denúncia já registrada ou pedido não disponível'; end if;
end;$$;
create or replace function public.express_resolve_report(p_id uuid) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not exists(select 1 from public.express_admins where id=auth.uid()) then raise exception 'Acesso exclusivo do administrador'; end if;
 update public.express_reports set status='reviewed' where id=p_id;
end;$$;
revoke all on function public.express_arrive(text),public.express_review(text,integer),public.express_favorite_driver(text),public.express_report(text,text),public.express_resolve_report(uuid) from public,anon;
grant execute on function public.express_arrive(text),public.express_review(text,integer),public.express_favorite_driver(text),public.express_report(text,text),public.express_resolve_report(uuid) to authenticated;
commit;

-- 4.1: passageiro informa destino e GPS; motorista informa preço.
begin;
create or replace function public.express_create_request(p_id text,p_data jsonb) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype;
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select data into pr from public.express_profiles where id=auth.uid();
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Complete seu perfil'; end if;
if k is null or k not in ('passenger','parcel','piece') or t is null or (k='passenger' and (t not in ('carro','lotacao') or seats not between 1 and 8)) or (k<>'passenger' and t not in ('moto','lotacao','uber')) then raise exception 'Modalidade inválida'; end if;
if k='passenger' then fee:=0; if lat='' or lng='' then raise exception 'Envie a localização GPS'; end if; end if;
if fee<0 or fee>10000 then raise exception 'Valor inválido'; end if;
if length(trim(coalesce(p_data->>'fromCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'toCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'dropoff',''))) not between 1 and 240 or length(coalesce(p_data->>'pickup',''))>240 or length(coalesce(p_data->>'note',''))>500 then raise exception 'Endereço ou observação inválida'; end if;
if (lat='' and lng<>'') or (lng='' and lat<>'') then raise exception 'GPS inválido'; end if;
if lat<>'' and (lat !~ '^-?[0-9]+(\.[0-9]+)?$' or lng !~ '^-?[0-9]+(\.[0-9]+)?$' or abs(lat::numeric)>90 or abs(lng::numeric)>180) then raise exception 'GPS inválido'; end if;
if lat='' and trim(coalesce(p_data->>'pickup',''))='' then raise exception 'Informe um endereço ou GPS'; end if;
if k<>'passenger' and length(trim(coalesce(p_data->>'part',''))) not between 1 and 160 then raise exception 'Descreva a encomenda'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid;
if not found or r.owner_id=auth.uid() or t<>'lotacao' then raise exception 'Viagem indisponível'; end if;
if k='passenger' and (coalesce((r.data->>'seats')::integer,0)<seats or not exists(select 1 from public.express_drivers where id=r.owner_id)) then raise exception 'Vagas ou motorista indisponíveis'; end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',k='passenger','fareConfirmed',false,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now()),case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$$;

create or replace function public.express_quote_fare(p_id text,p_amount numeric) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null or p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<=0 or p_amount>10000 or p_amount<>round(p_amount,2) then raise exception 'Valor inválido'; end if;
 update public.express_deliveries set data=data||jsonb_build_object('fee',p_amount,'fareConfirmed',false)
 where id=p_id and driver_id=auth.uid() and state='accepted' and data->>'kind'='passenger' and data->>'fareFlow'='true' and coalesce(data->>'fareConfirmed','false')<>'true';
 if not found then raise exception 'Solicitação não disponível para informar valor'; end if;
end;$$;
create or replace function public.express_confirm_fare(p_id text,p_amount numeric) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null or p_amount is null or p_amount<=0 or p_amount>10000 then raise exception 'Valor inválido'; end if;
 update public.express_deliveries set data=data||'{"fareConfirmed":true}'::jsonb
 where id=p_id and owner_id=auth.uid() and state='accepted' and data->>'kind'='passenger' and data->>'fareFlow'='true' and coalesce(data->>'fareConfirmed','false')<>'true' and (data->>'fee')::numeric=p_amount;
 if not found then raise exception 'Valor mudou ou solicitação indisponível'; end if;
end;$$;
create or replace function public.express_fare_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if new.state='picked' and old.state<>'picked' and old.data->>'kind'='passenger' and old.data->>'fareFlow'='true' and coalesce(old.data->>'fareConfirmed','false')<>'true' then raise exception 'Aguarde o passageiro confirmar o valor'; end if;
 return new;
end;$$;
drop trigger if exists express_fare_guard_trigger on public.express_deliveries;
create trigger express_fare_guard_trigger before update of state on public.express_deliveries for each row execute function public.express_fare_guard();
revoke all on function public.express_quote_fare(text,numeric),public.express_confirm_fare(text,numeric),public.express_fare_guard() from public,anon,authenticated;
grant execute on function public.express_quote_fare(text,numeric),public.express_confirm_fare(text,numeric) to authenticated;
commit;

-- 4.1: passageiro informa destino e GPS; motorista informa preço.

create or replace function public.express_create_request(p_id text,p_data jsonb) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype;
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select data into pr from public.express_profiles where id=auth.uid();
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Complete seu perfil'; end if;
if k is null or k not in ('passenger','parcel','piece') or t is null or (k='passenger' and (t not in ('carro','lotacao') or seats not between 1 and 8)) or (k<>'passenger' and t not in ('moto','lotacao','uber')) then raise exception 'Modalidade inválida'; end if;
if t<>'uber' then fee:=0; end if;
if k='passenger' then if lat='' or lng='' then raise exception 'Envie a localização GPS'; end if; end if;
if fee<0 or fee>10000 then raise exception 'Valor inválido'; end if;
if length(trim(coalesce(p_data->>'fromCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'toCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'dropoff',''))) not between 1 and 240 or length(coalesce(p_data->>'pickup',''))>240 or length(coalesce(p_data->>'note',''))>500 then raise exception 'Endereço ou observação inválida'; end if;
if (lat='' and lng<>'') or (lng='' and lat<>'') then raise exception 'GPS inválido'; end if;
if lat<>'' and (lat !~ '^-?[0-9]+(\.[0-9]+)?$' or lng !~ '^-?[0-9]+(\.[0-9]+)?$' or abs(lat::numeric)>90 or abs(lng::numeric)>180) then raise exception 'GPS inválido'; end if;
if lat='' and trim(coalesce(p_data->>'pickup',''))='' then raise exception 'Informe um endereço ou GPS'; end if;
if k<>'passenger' and length(trim(coalesce(p_data->>'part',''))) not between 1 and 160 then raise exception 'Descreva a encomenda'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid;
if not found or r.owner_id=auth.uid() or t<>'lotacao' then raise exception 'Viagem indisponível'; end if;
if k='passenger' and (coalesce((r.data->>'seats')::integer,0)<seats or not exists(select 1 from public.express_drivers where id=r.owner_id)) then raise exception 'Vagas ou motorista indisponíveis'; end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',t<>'uber','fareConfirmed',false,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now()),case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$$;

create or replace function public.express_quote_fare(p_id text,p_amount numeric) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null or p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<=0 or p_amount>10000 or p_amount<>round(p_amount,2) then raise exception 'Valor inválido'; end if;
 update public.express_deliveries set data=data||jsonb_build_object('fee',p_amount,'fareConfirmed',false)
 where id=p_id and driver_id=auth.uid() and state='accepted' and data->>'fareFlow'='true' and coalesce(data->>'fareConfirmed','false')<>'true';
 if not found then raise exception 'Solicitação não disponível para informar valor'; end if;
end;$$;
create or replace function public.express_confirm_fare(p_id text,p_amount numeric) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null or p_amount is null or p_amount<=0 or p_amount>10000 then raise exception 'Valor inválido'; end if;
 update public.express_deliveries set data=data||'{"fareConfirmed":true}'::jsonb
 where id=p_id and owner_id=auth.uid() and state='accepted' and data->>'fareFlow'='true' and coalesce(data->>'fareConfirmed','false')<>'true' and (data->>'fee')::numeric=p_amount;
 if not found then raise exception 'Valor mudou ou solicitação indisponível'; end if;
end;$$;
create or replace function public.express_fare_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if new.state='picked' and old.state<>'picked' and old.data->>'fareFlow'='true' and coalesce(old.data->>'fareConfirmed','false')<>'true' then raise exception 'Aguarde o cliente confirmar o valor'; end if;
 return new;
end;$$;
drop trigger if exists express_fare_guard_trigger on public.express_deliveries;
create trigger express_fare_guard_trigger before update of state on public.express_deliveries for each row execute function public.express_fare_guard();
revoke all on function public.express_quote_fare(text,numeric),public.express_confirm_fare(text,numeric),public.express_fare_guard() from public,anon,authenticated;
grant execute on function public.express_quote_fare(text,numeric),public.express_confirm_fare(text,numeric) to authenticated;

-- 5.0 launch safety

create table if not exists public.express_boarding_codes(request_id text primary key references public.express_deliveries(id) on delete cascade,code text not null check(code ~ '^[0-9]{4}$'), attempts integer not null default 0,verified boolean not null default false);
alter table public.express_boarding_codes enable row level security;
revoke all on public.express_boarding_codes from public,anon,authenticated;
grant select(request_id,code,verified) on public.express_boarding_codes to authenticated;
create policy boarding_owner on public.express_boarding_codes for select to authenticated using(exists(select 1 from public.express_deliveries d where d.id=request_id and d.owner_id=auth.uid() and d.state='accepted'));
create or replace function public.express_boarding_create() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
if new.data->>'kind'='passenger' then insert into public.express_boarding_codes(request_id,code) values(new.id,lpad(floor(random()*10000)::int::text,4,'0')) on conflict do nothing; end if;
return new; end;$$;
create trigger express_boarding_create_trigger after insert on public.express_deliveries for each row execute function public.express_boarding_create();
create or replace function public.express_boarding_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
if new.state='picked' and old.state='accepted' and exists(select 1 from public.express_boarding_codes c where c.request_id=new.id and not c.verified) then raise exception 'Confirme o código de embarque'; end if;
return new; end;$$;
create trigger express_boarding_guard_trigger before update of state on public.express_deliveries for each row execute function public.express_boarding_guard();
create or replace function public.express_board(p_id text,p_code text) returns text language plpgsql security definer set search_path=public,pg_temp as $$
declare d public.express_deliveries%rowtype; c public.express_boarding_codes%rowtype;
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select * into d from public.express_deliveries where id=p_id and driver_id=auth.uid() and state='accepted' and data->>'kind'='passenger' for update;
if not found or coalesce(d.data->>'fareConfirmed','false')<>'true' then return 'Pedido indisponível ou valor ainda não confirmado'; end if;
select * into c from public.express_boarding_codes where request_id=p_id for update;
if not found then return 'Código indisponível para pedido antigo'; end if;
if c.attempts>=5 then return 'Código bloqueado. Procure o suporte.'; end if;
if p_code is null or p_code<>c.code then update public.express_boarding_codes set attempts=attempts+1 where request_id=p_id; return 'Código incorreto. Restam '||(4-c.attempts)::text||' tentativas.'; end if;
update public.express_boarding_codes set verified=true where request_id=p_id;
update public.express_deliveries set state='picked' where id=p_id;
return 'OK';
end;$$;
create or replace function public.express_reset_boarding(p_id text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
if not exists(select 1 from public.express_admins where id=auth.uid()) then raise exception 'Acesso exclusivo da administração'; end if;
update public.express_boarding_codes set attempts=0,code=lpad(floor(random()*10000)::int::text,4,'0') where request_id=p_id and not verified and exists(select 1 from public.express_deliveries d where d.id=p_id and state='accepted');
if not found then raise exception 'Pedido indisponível'; end if; end;$$;
create table if not exists public.express_support(id uuid primary key default gen_random_uuid(),owner_id uuid not null references auth.users on delete cascade default auth.uid(),message text not null check(length(trim(message)) between 10 and 1000),status text not null default 'open' check(status in ('open','resolved')),created_at timestamptz not null default now());
alter table public.express_support enable row level security;
revoke all on public.express_support from public,anon,authenticated;
grant select,insert(message),update(status) on public.express_support to authenticated;
create policy support_read on public.express_support for select to authenticated using(owner_id=auth.uid() or exists(select 1 from public.express_admins where id=auth.uid()));
create policy support_insert on public.express_support for insert to authenticated with check(owner_id=auth.uid() and status='open');
create policy support_admin_update on public.express_support for update to authenticated using(exists(select 1 from public.express_admins where id=auth.uid())) with check(exists(select 1 from public.express_admins where id=auth.uid()));
create or replace function public.express_admin_summary() returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
begin
if not exists(select 1 from public.express_admins where id=auth.uid()) then raise exception 'Acesso exclusivo da administração'; end if;
return jsonb_build_object('users',(select count(*) from auth.users),'drivers',(select count(*) from public.express_drivers),'requests',(select count(*) from public.express_deliveries),'completed',(select count(*) from public.express_deliveries where state='delivered'),'cancelled',(select count(*) from public.express_deliveries where state='cancelled'),'paid_cents',(select coalesce(sum(amount_cents),0) from public.express_trip_fees where status='paid'),'pending_cents',(select coalesce(sum(amount_cents),0) from public.express_trip_fees where status='pending'),'support',(select count(*) from public.express_support where status='open'));
end;$$;
create table if not exists public.express_presence(id uuid primary key references auth.users on delete cascade,seen_at timestamptz not null default now());
alter table public.express_presence enable row level security;
revoke all on public.express_presence from public,anon,authenticated;
create or replace function public.express_heartbeat() returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
if exists(select 1 from public.express_profiles p join public.express_drivers d on d.id=p.id where p.id=auth.uid() and p.data->>'role'='motorista' and p.data->>'online'='true') then
insert into public.express_presence(id,seen_at) values(auth.uid(),now()) on conflict(id) do update set seen_at=excluded.seen_at;
else delete from public.express_presence where id=auth.uid(); end if;end;$$;
create or replace function public.express_driver_counts() returns table(city text,total bigint) language sql stable security definer set search_path=public,pg_temp as $$
select left(p.data->>'city',80),count(*) from public.express_profiles p join public.express_drivers d on d.id=p.id join public.express_presence h on h.id=p.id where auth.uid() is not null and p.data->>'role'='motorista' and p.data->>'online'='true' and h.seen_at>now()-interval '2 minutes' and coalesce(p.data->>'city','')<>'' group by 1
$$;
revoke all on function public.express_boarding_create(),public.express_boarding_guard(),public.express_board(text,text),public.express_reset_boarding(text),public.express_admin_summary(),public.express_heartbeat(),public.express_driver_counts() from public,anon,authenticated;
grant execute on function public.express_board(text,text),public.express_reset_boarding(text),public.express_admin_summary(),public.express_heartbeat(),public.express_driver_counts() to authenticated;
-- Block access to platform's auto-RLS helper from clients if present.
do $$ begin if to_regprocedure('public.rls_auto_enable()') is not null then execute 'revoke execute on function public.rls_auto_enable() from public,anon,authenticated'; end if; end $$;

-- 5.1 Corrida urbana Mazagão
-- 4.1: passageiro informa destino e GPS; motorista informa preço.

create or replace function public.express_create_request(p_id text,p_data jsonb) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype;
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select data into pr from public.express_profiles where id=auth.uid();
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Complete seu perfil'; end if;
if k is null or k not in ('passenger','parcel','piece') or t is null or (k='passenger' and (t not in ('carro','lotacao','urbano') or seats not between 1 and 8)) or (k<>'passenger' and t not in ('moto','lotacao','uber')) then raise exception 'Modalidade inválida'; end if;
if t='urbano' and (p_data->>'fromCity' is distinct from 'Mazagão' or p_data->>'toCity' is distinct from 'Mazagão' or length(trim(coalesce(p_data->>'dropoff',''))) < 3 or rid<>'') then raise exception 'Corrida urbana: informe destino dentro de Mazagão'; end if;
if t<>'uber' then fee:=0; end if;
if k='passenger' then if lat='' or lng='' then raise exception 'Envie a localização GPS'; end if; end if;
if fee<0 or fee>10000 then raise exception 'Valor inválido'; end if;
if length(trim(coalesce(p_data->>'fromCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'toCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'dropoff',''))) not between 1 and 240 or length(coalesce(p_data->>'pickup',''))>240 or length(coalesce(p_data->>'note',''))>500 then raise exception 'Endereço ou observação inválida'; end if;
if (lat='' and lng<>'') or (lng='' and lat<>'') then raise exception 'GPS inválido'; end if;
if lat<>'' and (lat !~ '^-?[0-9]+(\.[0-9]+)?$' or lng !~ '^-?[0-9]+(\.[0-9]+)?$' or abs(lat::numeric)>90 or abs(lng::numeric)>180) then raise exception 'GPS inválido'; end if;
if lat='' and trim(coalesce(p_data->>'pickup',''))='' then raise exception 'Informe um endereço ou GPS'; end if;
if k<>'passenger' and length(trim(coalesce(p_data->>'part',''))) not between 1 and 160 then raise exception 'Descreva a encomenda'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid;
if not found or r.owner_id=auth.uid() or t<>'lotacao' then raise exception 'Viagem indisponível'; end if;
if k='passenger' and (coalesce((r.data->>'seats')::integer,0)<seats or not exists(select 1 from public.express_drivers where id=r.owner_id)) then raise exception 'Vagas ou motorista indisponíveis'; end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',t<>'uber','fareConfirmed',false,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now()),case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$$;


revoke all on function public.express_create_request(text,jsonb) from public,anon;
grant execute on function public.express_create_request(text,jsonb) to authenticated;

-- 5.4 lotação coletiva

create table public.express_route_departures(route_id text primary key references public.express_routes(id) on delete restrict,started_at timestamptz not null default now());
alter table public.express_route_departures enable row level security;
revoke all on public.express_route_departures from public,anon,authenticated;
create or replace function public.express_lotacao_counts() returns table(route_id text,capacity integer,reserved bigint,confirmed bigint,boarded bigint,started boolean) language sql stable security definer set search_path=public,pg_temp as $$
select r.id,coalesce((r.data->>'seats')::integer,0),coalesce(sum((d.data->>'seats')::integer) filter(where d.state in ('open','accepted','picked','delivered')),0),coalesce(sum((d.data->>'seats')::integer) filter(where d.state in ('accepted','picked','delivered') and d.data->>'fareConfirmed'='true'),0),coalesce(sum((d.data->>'seats')::integer) filter(where d.state in ('picked','delivered')),0),exists(select 1 from public.express_route_departures x where x.route_id=r.id)
from public.express_routes r left join public.express_deliveries d on d.data->>'routeId'=r.id and d.data->>'kind'='passenger' where auth.uid() is not null and coalesce((r.data->>'seats')::integer,0)>=2 group by r.id,r.data
$$;
create or replace function public.express_start_lotacao(p_id text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare r public.express_routes%rowtype; n integer; boarded integer;
begin
if auth.uid() is null then raise exception 'Entre na conta'; end if;
select * into r from public.express_routes where id=p_id and owner_id=auth.uid() for update;
if not found or not exists(select 1 from public.express_drivers where id=auth.uid()) then raise exception 'Apenas o motorista aprovado da lotação pode iniciar'; end if;
n:=coalesce((r.data->>'seats')::integer,0);
select coalesce(sum((d.data->>'seats')::integer),0) into boarded from public.express_deliveries d where d.data->>'routeId'=p_id and d.data->>'kind'='passenger' and d.driver_id=auth.uid() and d.state='picked' and d.data->>'fareConfirmed'='true' and exists(select 1 from public.express_boarding_codes c where c.request_id=d.id and c.verified);
if n<2 or boarded<>n then raise exception 'Aguarde o embarque de todos os passageiros (% de %)',boarded,n; end if;
insert into public.express_route_departures(route_id) values(p_id) on conflict do nothing;
end;$$;
create or replace function public.express_lotacao_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
if new.data->>'kind'='passenger' and new.data->>'type'='lotacao' and new.state='delivered' and old.state<>'delivered' and not exists(select 1 from public.express_route_departures where route_id=new.data->>'routeId') then raise exception 'A lotação ainda não iniciou a viagem'; end if;
return new;end;$$;
create trigger express_lotacao_guard_trigger before update of state on public.express_deliveries for each row execute function public.express_lotacao_guard();
create or replace function public.express_route_delete_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
if exists(select 1 from public.express_deliveries where data->>'routeId'=old.id and state in ('open','accepted','picked')) then raise exception 'Há reservas ou pedidos ativos nesta lotação'; end if;
return old;end;$$;
create trigger express_route_delete_guard_trigger before delete on public.express_routes for each row execute function public.express_route_delete_guard();
alter table public.express_routes add constraint express_route_seats_valid check(coalesce((data->>'seats')::integer,0)=0 or coalesce((data->>'seats')::integer,0) between 2 and 20);
create or replace function public.express_create_request(p_id text,p_data jsonb) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype;
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select data into pr from public.express_profiles where id=auth.uid();
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Complete seu perfil'; end if;
if k is null or k not in ('passenger','parcel','piece') or t is null or (k='passenger' and (t not in ('carro','lotacao','urbano') or seats not between 1 and 8)) or (k<>'passenger' and t not in ('moto','lotacao','uber')) then raise exception 'Modalidade inválida'; end if;
if t='urbano' and (p_data->>'fromCity' is distinct from 'Mazagão' or p_data->>'toCity' is distinct from 'Mazagão' or length(trim(coalesce(p_data->>'dropoff',''))) < 3 or rid<>'') then raise exception 'Corrida urbana: informe destino dentro de Mazagão'; end if;
if t<>'uber' then fee:=0; end if;
if k='passenger' then if lat='' or lng='' then raise exception 'Envie a localização GPS'; end if; end if;
if fee<0 or fee>10000 then raise exception 'Valor inválido'; end if;
if length(trim(coalesce(p_data->>'fromCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'toCity',''))) not between 1 and 80 or length(trim(coalesce(p_data->>'dropoff',''))) not between 1 and 240 or length(coalesce(p_data->>'pickup',''))>240 or length(coalesce(p_data->>'note',''))>500 then raise exception 'Endereço ou observação inválida'; end if;
if (lat='' and lng<>'') or (lng='' and lat<>'') then raise exception 'GPS inválido'; end if;
if lat<>'' and (lat !~ '^-?[0-9]+(\.[0-9]+)?$' or lng !~ '^-?[0-9]+(\.[0-9]+)?$' or abs(lat::numeric)>90 or abs(lng::numeric)>180) then raise exception 'GPS inválido'; end if;
if lat='' and trim(coalesce(p_data->>'pickup',''))='' then raise exception 'Informe um endereço ou GPS'; end if;
if k<>'passenger' and length(trim(coalesce(p_data->>'part',''))) not between 1 and 160 then raise exception 'Descreva a encomenda'; end if;
if k='passenger' and t='lotacao' and rid='' then raise exception 'Escolha uma lotação publicada para reservar vagas'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid for update;
if not found or r.owner_id=auth.uid() or t<>'lotacao' then raise exception 'Viagem indisponível'; end if;
if exists(select 1 from public.express_route_departures where route_id=rid) then raise exception 'Lotação já saiu'; end if;
if k='passenger' then
if coalesce((r.data->>'seats')::integer,0)<2 or not exists(select 1 from public.express_drivers where id=r.owner_id) or (r.data->>'when')::timestamptz < date_trunc('day',now() at time zone 'America/Belem') at time zone 'America/Belem' then raise exception 'Lotação indisponível'; end if;
if p_data->>'fromCity' is distinct from r.data->>'fromCity' or p_data->>'toCity' is distinct from r.data->>'toCity' then raise exception 'Origem ou destino não corresponde à lotação'; end if;
if seats+(select coalesce(sum((d.data->>'seats')::integer),0) from public.express_deliveries d where d.data->>'routeId'=rid and d.data->>'kind'='passenger' and d.state in ('open','accepted','picked','delivered'))>(r.data->>'seats')::integer then raise exception 'Não há vagas suficientes'; end if;
end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',t<>'uber','fareConfirmed',false,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now()),case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$$;
create or replace function public.express_claim(p_id text) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare pr jsonb; d public.express_deliveries%rowtype; r public.express_routes%rowtype; reserved integer; rid text;
begin
select data into pr from public.express_profiles where id=auth.uid() and data->>'role'='motorista';
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Perfil de motorista necessário'; end if;
select * into d from public.express_deliveries where id=p_id and state='open' and owner_id<>auth.uid() for update;
if not found then raise exception 'Corrida indisponível'; end if;
rid:=coalesce(d.data->>'routeId','');
if d.data->>'kind'='passenger' and d.data->>'type'='lotacao' and rid='' then raise exception 'Solicite vaga em uma lotação publicada'; end if;
if d.data->>'kind'='passenger' and not exists(select 1 from public.express_drivers where id=auth.uid()) then raise exception 'Motorista ainda não aprovado'; end if;
if rid<>'' then
select * into r from public.express_routes where id=rid and owner_id=auth.uid() for update;
if not found then raise exception 'Viagem não disponível para este motorista'; end if;
if exists(select 1 from public.express_route_departures where route_id=rid) then raise exception 'Lotação já saiu'; end if;
if d.data->>'kind'='passenger' then
select coalesce(sum((data->>'seats')::integer),0) into reserved from public.express_deliveries where data->>'routeId'=rid and data->>'kind'='passenger' and state in ('accepted','picked','delivered');
if reserved+(d.data->>'seats')::integer>coalesce((r.data->>'seats')::integer,0) then raise exception 'Não há vagas suficientes'; end if;
end if;
end if;
update public.express_deliveries set state='accepted',driver_id=auth.uid(),driver_name=pr->>'name',driver_phone=pr->>'phone',driver_vehicle=pr->>'vehicle',driver_plate=pr->>'plate' where id=p_id;
end;$$;
revoke all on function public.express_lotacao_counts(),public.express_start_lotacao(text),public.express_lotacao_guard(),public.express_route_delete_guard() from public,anon,authenticated;
grant execute on function public.express_lotacao_counts(),public.express_start_lotacao(text) to authenticated;

-- 5.16 beta: comissão percentual simulada, sem pagamentos reais.
begin;
alter table public.express_fee_settings add column if not exists commission_percent numeric(5,2) not null default 7 check (commission_percent between 0 and 100);
insert into public.express_fee_settings(id) values(1) on conflict(id) do nothing;
alter table public.express_trip_fees add column if not exists commission_percent numeric(5,2) check (commission_percent between 0 and 100);
alter table public.express_trip_fees add column if not exists base_cents integer check (base_cents between 0 and 1000000);
alter table public.express_trip_fees drop constraint if exists express_trip_fees_amount_cents_check;
alter table public.express_trip_fees add constraint express_trip_fees_amount_cents_check check(amount_cents between 0 and 1000000);
alter table public.express_trip_fees alter column amount_cents set default 0;
create or replace function public.express_confirm_fare(p_id text,p_amount numeric) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare pct numeric;
begin
 if auth.uid() is null or p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<=0 or p_amount>10000 or p_amount<>round(p_amount,2) then raise exception 'Valor inválido'; end if;
 select commission_percent into pct from public.express_fee_settings where id=1;
 pct:=coalesce(pct,7);
 update public.express_deliveries set data=data||'{"fareConfirmed":true}'::jsonb||case when data->>'kind'='passenger' then jsonb_build_object('commissionPercent',pct,'commissionCents',round(p_amount*pct)::integer) else '{}'::jsonb end
 where id=p_id and owner_id=auth.uid() and state='accepted' and data->>'fareFlow'='true' and coalesce(data->>'fareConfirmed','false')<>'true' and (data->>'fee')::numeric=p_amount;
 if not found then raise exception 'Valor mudou ou solicitação indisponível'; end if;
end;$$;
create or replace function public.express_fee_on_request() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if tg_op='UPDATE' then
  if new.state='cancelled' and old.state<>'cancelled' then
   update public.express_trip_fees set status=case when status='pending' then 'waived' when status='paid' then 'refund_due' else status end where request_id=new.id;
  elsif new.data->>'kind'='passenger' and new.data->>'fareConfirmed'='true' and coalesce(old.data->>'fareConfirmed','false')<>'true' and new.data ? 'commissionCents' then
   insert into public.express_trip_fees(request_id,owner_id,amount_cents,status,from_city,to_city,commission_percent,base_cents) values(new.id,new.owner_id,(new.data->>'commissionCents')::integer,'waived',new.data->>'fromCity',new.data->>'toCity',(new.data->>'commissionPercent')::numeric,round((new.data->>'fee')::numeric*100)::integer) on conflict(request_id) do nothing;
  end if;
 end if;
 return new;
end;$$;
revoke all on function public.express_fee_on_request() from public,anon,authenticated;
create or replace trigger express_fee_trigger after insert or update of state,data on public.express_deliveries for each row execute function public.express_fee_on_request();
revoke all on function public.express_confirm_fare(text,numeric) from public,anon,authenticated;
grant execute on function public.express_confirm_fare(text,numeric) to authenticated;
commit;
