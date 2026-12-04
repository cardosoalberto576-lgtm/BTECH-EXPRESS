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
