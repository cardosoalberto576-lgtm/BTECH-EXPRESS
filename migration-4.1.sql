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
