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
