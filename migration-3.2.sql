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
