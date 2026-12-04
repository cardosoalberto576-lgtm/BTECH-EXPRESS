-- Tarifas de lotação: preço salvo no perfil e congelado na publicação.
begin;
alter table public.express_fee_settings add column if not exists route_tariffs jsonb not null default '{"Mazagão|Macapá":[15,20],"Mazagão|Santana":[15,20],"Anauerapucu|Macapá":[15,20],"Anauerapucu|Santana":[15,20],"Anauerapucu|Mazagão":[10,12],"Santana|Macapá":[10,12]}'::jsonb;
alter table public.express_fee_settings add column if not exists urban_minimum numeric(7,2) not null default 7 check(urban_minimum>0 and urban_minimum<=1000);
alter table public.express_fee_settings add column if not exists urban_per_km numeric(7,2) not null default 2 check(urban_per_km>0 and urban_per_km<=1000);
create or replace function public.express_route_tariff_key(a text,b text) returns text language sql immutable set search_path=pg_catalog as $$
select case when (a='Mazagão' and b='Macapá') or (a='Macapá' and b='Mazagão') then 'Mazagão|Macapá'
when (a='Mazagão' and b='Santana') or (a='Santana' and b='Mazagão') then 'Mazagão|Santana'
when (a='Anauerapucu' and b='Macapá') or (a='Macapá' and b='Anauerapucu') then 'Anauerapucu|Macapá'
when (a='Anauerapucu' and b='Santana') or (a='Santana' and b='Anauerapucu') then 'Anauerapucu|Santana'
when (a='Anauerapucu' and b='Mazagão') or (a='Mazagão' and b='Anauerapucu') then 'Anauerapucu|Mazagão'
when (a='Santana' and b='Macapá') or (a='Macapá' and b='Santana') then 'Santana|Macapá' else null end
$$;
create or replace function public.express_route_fare_guard() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare k text; opts jsonb; price jsonb; p jsonb;
begin
 new.data:=new.data-'farePerSeat';
 if coalesce((new.data->>'seats')::integer,0)<2 then return new; end if;
 k:=public.express_route_tariff_key(new.data->>'fromCity',new.data->>'toCity');
 if k is null then return new; end if;
 select route_tariffs->k into opts from public.express_fee_settings where id=1;
 select data into p from public.express_profiles where id=new.owner_id;
 price:=p->'lotPrices'->((new.data->>'fromCity')||'|'||(new.data->>'toCity'));
 if jsonb_typeof(price) is distinct from 'number' or opts is null or not (opts @> jsonb_build_array(price)) then
  raise exception 'Cadastre um preço permitido para esta rota em Conta antes de anunciar';
 end if;
 if (price::text)::numeric<=0 or (price::text)::numeric>10000 or (price::text)::numeric<>round((price::text)::numeric,2) then raise exception 'Tarifa inválida'; end if;
 new.data:=new.data||jsonb_build_object('farePerSeat',price);
 return new;
end;$$;
revoke all on function public.express_route_fare_guard() from public,anon,authenticated;
drop trigger if exists express_route_fare_guard_trigger on public.express_routes;
create trigger express_route_fare_guard_trigger before insert on public.express_routes for each row execute function public.express_route_fare_guard();
CREATE OR REPLACE FUNCTION public.express_create_request(p_id text, p_data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype; fixed_fare boolean:=false; pct numeric; unit_price numeric;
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
if not exists(select 1 from public.express_drivers where id=r.owner_id) then raise exception 'Motorista da lotação não autorizado'; end if;
if exists(select 1 from public.express_route_departures where route_id=rid) then raise exception 'Lotação já saiu'; end if;
if k='passenger' then
if coalesce((r.data->>'seats')::integer,0)<2 or not exists(select 1 from public.express_drivers where id=r.owner_id) or (r.data->>'when')::timestamptz < date_trunc('day',now() at time zone 'America/Belem') at time zone 'America/Belem' then raise exception 'Lotação indisponível'; end if;
if p_data->>'fromCity' is distinct from r.data->>'fromCity' or p_data->>'toCity' is distinct from r.data->>'toCity' then raise exception 'Origem ou destino não corresponde à lotação'; end if;
if r.data ? 'farePerSeat' then
unit_price:=(r.data->>'farePerSeat')::numeric;
if unit_price<=0 or unit_price>10000 or seats*unit_price>10000 then raise exception 'Tarifa inválida'; end if;
fee:=unit_price*seats;
if coalesce((p_data->>'fee')::numeric,0)<>fee then raise exception 'Preço da lotação mudou ou versão antiga. Atualize o aplicativo e confira o preço antes de reservar'; end if;
select commission_percent into pct from public.express_fee_settings where id=1;
pct:=coalesce(pct,7); fixed_fare:=true;
end if;
if seats+(select coalesce(sum((d.data->>'seats')::integer),0) from public.express_deliveries d where d.data->>'routeId'=rid and d.data->>'kind'='passenger' and d.state in ('open','accepted','picked','delivered'))>(r.data->>'seats')::integer then raise exception 'Não há vagas suficientes'; end if;
end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',t<>'uber','fareConfirmed',fixed_fare,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now())||case when fixed_fare then jsonb_build_object('commissionPercent',pct,'commissionCents',round(fee*pct)::integer,'farePerSeat',unit_price) else '{}'::jsonb end||case when k='passenger' and t='urbano' then jsonb_build_object('requesterFirstName',left(split_part(trim(pr->>'name'),' ',1),60)) else '{}'::jsonb end,case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$function$;
create or replace function public.express_fee_on_request() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if tg_op='INSERT' then
 if new.data->>'kind'='passenger' and new.data->>'fareConfirmed'='true' and new.data ? 'commissionCents' then
  insert into public.express_trip_fees(request_id,owner_id,amount_cents,status,from_city,to_city,commission_percent,base_cents) values(new.id,new.owner_id,(new.data->>'commissionCents')::integer,'waived',new.data->>'fromCity',new.data->>'toCity',(new.data->>'commissionPercent')::numeric,round((new.data->>'fee')::numeric*100)::integer) on conflict(request_id) do nothing;
 end if;
 elsif tg_op='UPDATE' then
  if new.state='cancelled' and old.state<>'cancelled' then
   update public.express_trip_fees set status=case when status='pending' then 'waived' when status='paid' then 'refund_due' else status end where request_id=new.id;
  elsif new.data->>'kind'='passenger' and new.data->>'fareConfirmed'='true' and coalesce(old.data->>'fareConfirmed','false')<>'true' and new.data ? 'commissionCents' then
   insert into public.express_trip_fees(request_id,owner_id,amount_cents,status,from_city,to_city,commission_percent,base_cents) values(new.id,new.owner_id,(new.data->>'commissionCents')::integer,'waived',new.data->>'fromCity',new.data->>'toCity',(new.data->>'commissionPercent')::numeric,round((new.data->>'fee')::numeric*100)::integer) on conflict(request_id) do nothing;
  end if;
 end if;
 return new;
end;$$;
-- Corrige colisão entre variável de linha e alias SQL na aceitação.
CREATE OR REPLACE FUNCTION public.express_claim(p_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare pr jsonb; d public.express_deliveries%rowtype; r public.express_routes%rowtype; reserved integer; rid text;
begin
if auth.uid() is null or not exists(select 1 from public.express_drivers approved join public.express_profiles p on p.id=approved.id where approved.id=auth.uid() and p.data->>'role'='motorista') then raise exception 'Motorista ainda não autorizado pela administração'; end if;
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
end;$function$;
commit;
