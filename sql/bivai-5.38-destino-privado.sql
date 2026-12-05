CREATE OR REPLACE FUNCTION public.express_create_request(p_id text, p_data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare k text:=p_data->>'kind'; t text:=p_data->>'type'; rid text:=coalesce(p_data->>'routeId',''); seats integer:=coalesce((p_data->>'seats')::integer,0); fee numeric:=coalesce((p_data->>'fee')::numeric,0); pr jsonb; lat text:=coalesce(p_data->>'lat',''); lng text:=coalesce(p_data->>'lng',''); r public.express_routes%rowtype; fixed_fare boolean:=false; pct numeric; unit_price numeric; uq public.express_urban_quotes%rowtype; v text:=coalesce(nullif(p_data->>'requestedVehicle',''),'carro');
begin
if auth.uid() is null then raise exception 'Entre na sua conta'; end if;
select data into pr from public.express_profiles where id=auth.uid();
if coalesce(pr->>'name','')='' or coalesce(pr->>'phone','')='' then raise exception 'Complete seu perfil'; end if;
if k is null or k not in ('passenger','parcel','piece') or t is null or (k='passenger' and (t not in ('carro','lotacao','urbano') or seats not between 1 and 8)) or (k<>'passenger' and t not in ('moto','lotacao','uber')) then raise exception 'Modalidade inválida'; end if;
if k='passenger' and t in ('carro','urbano') and (v not in ('carro','moto') or (v='moto' and seats<>1)) then raise exception 'Selecione um veículo válido; moto leva apenas um passageiro'; end if;
if t='urbano' and (p_data->>'fromCity' is distinct from 'Mazagão' or p_data->>'toCity' is distinct from 'Mazagão' or length(trim(coalesce(p_data->>'dropoff',''))) < 3 or rid<>'') then raise exception 'Corrida urbana: informe destino dentro de Mazagão'; end if;
if t<>'uber' then fee:=0; end if;
if k='passenger' then if lat='' or lng='' then raise exception 'Envie a localização GPS'; end if; end if;
if coalesce(p_data->>'destinationLat','')<>'' or coalesce(p_data->>'destinationLng','')<>'' then
 if k<>'passenger' or t not in ('carro','lotacao') or coalesce(p_data->>'destinationLat','') !~ '^-?[0-9]+([.][0-9]{1,8})?$' or coalesce(p_data->>'destinationLng','') !~ '^-?[0-9]+([.][0-9]{1,8})?$' then raise exception 'Ponto de destino inválido'; end if;
 if (p_data->>'destinationLat')::numeric not between -2 and 5 or (p_data->>'destinationLng')::numeric not between -55 and -49 then raise exception 'Ponto de destino fora da área atendida'; end if;
end if;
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
if exists(select 1 from public.express_route_departures where route_id=rid) and (k <> 'passenger' or not exists(select 1 from public.express_deliveries live where live.data->>'routeId'=rid and live.data->>'kind'='passenger' and live.state in ('accepted','picked') and live.driver_id=r.owner_id)) then raise exception 'Lotação encerrada ou indisponível'; end if;
if k='passenger' then
if not exists(select 1 from public.express_profiles p where p.id=r.owner_id and p.data->>'vehicleType'='carro' and p.data->>'role'='motorista') then raise exception 'Motorista precisa confirmar o carro cadastrado para receber reservas'; end if;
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
if t='urbano' and coalesce(p_data->>'urbanQuoteId','')<>'' then
 select * into uq from public.express_urban_quotes where id=(p_data->>'urbanQuoteId')::uuid and owner_id=auth.uid() and expires_at>now() for update;
 if not found or uq.lat<>lat::numeric or uq.lng<>lng::numeric or uq.destination<>trim(p_data->>'dropoff') or uq.vehicle_type<>v or uq.fare<>coalesce((p_data->>'fee')::numeric,0) then raise exception 'Cotação urbana inválida ou vencida. Calcule novamente.'; end if;
 fee:=uq.fare; fixed_fare:=true;
 select commission_percent into pct from public.express_fee_settings where id=1; pct:=coalesce(pct,7);
 delete from public.express_urban_quotes where id=uq.id;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',t<>'uber','fareConfirmed',fixed_fare,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now())||case when fixed_fare then jsonb_build_object('commissionPercent',pct,'commissionCents',round(fee*pct)::integer,'farePerSeat',unit_price) else '{}'::jsonb end||case when t='urbano' and fixed_fare then jsonb_build_object('urbanDistanceMeters',uq.distance_m) else '{}'::jsonb end||case when k='passenger' and t in ('carro','urbano') then jsonb_build_object('requestedVehicle',v) else '{}'::jsonb end||case when k='passenger' and t='urbano' then jsonb_build_object('requesterFirstName',left(split_part(trim(pr->>'name'),' ',1),60)) else '{}'::jsonb end,case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone')||case when k='passenger' and t in ('carro','lotacao') and coalesce(p_data->>'destinationLat','')<>'' then jsonb_build_object('destinationLat',(p_data->>'destinationLat')::numeric,'destinationLng',(p_data->>'destinationLng')::numeric) else '{}'::jsonb end);
end;$function$;
