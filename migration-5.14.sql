-- Todas as modalidades exigem aprovação administrativa.
alter policy routes_insert on public.express_routes with check (owner_id=auth.uid() and exists(select 1 from public.express_profiles p where p.id=auth.uid() and p.data->>'role'='motorista') and exists(select 1 from public.express_drivers d where d.id=auth.uid()));
alter policy profile_own on public.express_profiles with check (id=auth.uid() and data->>'role' in ('assistencia','motorista','passageiro') and (coalesce(data->>'online','false')<>'true' or (data->>'role'='motorista' and exists(select 1 from public.express_drivers d where d.id=auth.uid()))));
alter policy delivery_read on public.express_deliveries using (owner_id=auth.uid() or driver_id=auth.uid() or (state='open' and exists(select 1 from public.express_drivers d where d.id=auth.uid()) and exists(select 1 from public.express_profiles p where p.id=auth.uid() and p.data->>'role'='motorista') and (coalesce(data->>'routeId','')='' or exists(select 1 from public.express_routes r where r.id=express_deliveries.data->>'routeId' and r.owner_id=auth.uid()))));
CREATE OR REPLACE FUNCTION public.express_advance(p_id text, p_state text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
if p_state='picked' then if auth.uid() is null or not exists(select 1 from public.express_drivers d join public.express_profiles p on p.id=d.id where d.id=auth.uid() and p.data->>'role'='motorista') then raise exception 'Motorista ainda não autorizado pela administração'; end if; end if;
update public.express_deliveries set state=p_state where id=p_id and ((state='accepted' and p_state='picked' and driver_id=auth.uid()) or (state in ('picked','external') and p_state='delivered' and owner_id=auth.uid()) or (state in ('open','external','accepted') and p_state='cancelled' and owner_id=auth.uid()));
if not found then raise exception 'Mudança de status não autorizada'; end if;
end;$function$;
CREATE OR REPLACE FUNCTION public.express_arrive(p_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
if auth.uid() is null or not exists(select 1 from public.express_drivers d join public.express_profiles p on p.id=d.id where d.id=auth.uid() and p.data->>'role'='motorista') then raise exception 'Motorista ainda não autorizado pela administração'; end if;
 update public.express_deliveries set data=data||'{"arrived":true}'::jsonb where id=p_id and driver_id=auth.uid() and state='accepted';
 if not found then raise exception 'Corrida não disponível'; end if;
end;$function$;
CREATE OR REPLACE FUNCTION public.express_claim(p_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare pr jsonb; d public.express_deliveries%rowtype; r public.express_routes%rowtype; reserved integer; rid text;
begin
if auth.uid() is null or not exists(select 1 from public.express_drivers d join public.express_profiles p on p.id=d.id where d.id=auth.uid() and p.data->>'role'='motorista') then raise exception 'Motorista ainda não autorizado pela administração'; end if;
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
CREATE OR REPLACE FUNCTION public.express_create_request(p_id text, p_data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
if not exists(select 1 from public.express_drivers where id=r.owner_id) then raise exception 'Motorista da lotação não autorizado'; end if;
if exists(select 1 from public.express_route_departures where route_id=rid) then raise exception 'Lotação já saiu'; end if;
if k='passenger' then
if coalesce((r.data->>'seats')::integer,0)<2 or not exists(select 1 from public.express_drivers where id=r.owner_id) or (r.data->>'when')::timestamptz < date_trunc('day',now() at time zone 'America/Belem') at time zone 'America/Belem' then raise exception 'Lotação indisponível'; end if;
if p_data->>'fromCity' is distinct from r.data->>'fromCity' or p_data->>'toCity' is distinct from r.data->>'toCity' then raise exception 'Origem ou destino não corresponde à lotação'; end if;
if seats+(select coalesce(sum((d.data->>'seats')::integer),0) from public.express_deliveries d where d.data->>'routeId'=rid and d.data->>'kind'='passenger' and d.state in ('open','accepted','picked','delivered'))>(r.data->>'seats')::integer then raise exception 'Não há vagas suficientes'; end if;
end if;
end if;
insert into public.express_deliveries(id,owner_id,data,state) values(p_id,auth.uid(),jsonb_build_object('kind',k,'type',t,'fareFlow',t<>'uber','fareConfirmed',false,'routeId',rid,'seats',case when k='passenger' then seats else 0 end,'fee',case when t='uber' then 0 else fee end,'fromCity',p_data->>'fromCity','toCity',p_data->>'toCity','when',left(coalesce(p_data->>'when',''),32),'created',now()),case when t='uber' then 'external' else 'open' end);
insert into public.express_private(id,data) values(p_id,jsonb_build_object('part',case when k='passenger' then 'Transporte de passageiros' else p_data->>'part' end,'pickup',p_data->>'pickup','dropoff',p_data->>'dropoff','note',p_data->>'note','lat',lat,'lng',lng,'accuracy',left(coalesce(p_data->>'accuracy',''),12),'owner',pr->>'name','contact',pr->>'phone'));
end;$function$;
CREATE OR REPLACE FUNCTION public.express_driver_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if new.state='accepted' and old.state='open' then
  if not exists(select 1 from public.express_drivers where id=new.driver_id) then raise exception 'Motorista não autorizado'; end if;
  if not exists(select 1 from public.express_profiles p where p.id=new.driver_id and p.data->>'role'='motorista' and p.data->>'online'='true') then raise exception 'Motorista precisa estar online'; end if;
 end if;
 if new.state='delivered' and old.state<>'delivered' then new.data:=new.data||jsonb_build_object('completedAt',to_char(now() at time zone 'America/Belem','YYYY-MM-DD')); end if;
 return new;
end;$function$;
CREATE OR REPLACE FUNCTION public.express_quote_fare(p_id text, p_amount numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
if auth.uid() is null or not exists(select 1 from public.express_drivers d join public.express_profiles p on p.id=d.id where d.id=auth.uid() and p.data->>'role'='motorista') then raise exception 'Motorista ainda não autorizado pela administração'; end if;
 if auth.uid() is null or p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<=0 or p_amount>10000 or p_amount<>round(p_amount,2) then raise exception 'Valor inválido'; end if;
 update public.express_deliveries set data=data||jsonb_build_object('fee',p_amount,'fareConfirmed',false)
 where id=p_id and driver_id=auth.uid() and state='accepted' and data->>'fareFlow'='true' and coalesce(data->>'fareConfirmed','false')<>'true';
 if not found then raise exception 'Solicitação não disponível para informar valor'; end if;
end;$function$;
CREATE OR REPLACE FUNCTION public.express_start_lotacao(p_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r public.express_routes%rowtype; n integer; boarded bigint; reserved bigint;
begin
if auth.uid() is null or not exists(select 1 from public.express_drivers d join public.express_profiles p on p.id=d.id where d.id=auth.uid() and p.data->>'role'='motorista') then raise exception 'Motorista ainda não autorizado pela administração'; end if;
if auth.uid() is null then raise exception 'Entre na conta'; end if;
select * into r from public.express_routes where id=p_id and owner_id=auth.uid() for update;
if not found or not exists(select 1 from public.express_drivers where id=auth.uid()) then raise exception 'Apenas o motorista aprovado da lotação pode iniciar'; end if;
if exists(select 1 from public.express_route_departures where route_id=p_id) then return; end if;
n:=coalesce((r.data->>'seats')::integer,0);
select coalesce(sum((d.data->>'seats')::integer),0),
coalesce(sum((d.data->>'seats')::integer) filter(where d.driver_id=auth.uid() and d.state='picked' and (coalesce(d.data->>'fareFlow','false')<>'true' or d.data->>'fareConfirmed'='true')),0)
into reserved,boarded from public.express_deliveries d where d.data->>'routeId'=p_id and d.data->>'kind'='passenger' and d.state in ('open','accepted','picked','delivered');
if n<2 or boarded<1 or boarded>n then raise exception 'Confirme pelo menos um embarque válido antes de iniciar'; end if;
if reserved<>boarded then raise exception 'Há reservas pendentes: confirme os embarques ou solicite o cancelamento antes de sair'; end if;
insert into public.express_route_departures(route_id) values(p_id) on conflict do nothing;
end;$function$;
