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
if not exists(select 1 from public.express_profiles p where p.id=auth.uid() and p.data->>'vehicleType'='carro') then raise exception 'Somente carro pode iniciar lotação'; end if;
n:=coalesce((r.data->>'seats')::integer,0);
select coalesce(sum((d.data->>'seats')::integer),0),
coalesce(sum((d.data->>'seats')::integer) filter(where d.driver_id=auth.uid() and d.state='picked' and (coalesce(d.data->>'fareFlow','false')<>'true' or d.data->>'fareConfirmed'='true')),0)
into reserved,boarded from public.express_deliveries d where d.data->>'routeId'=p_id and d.data->>'kind'='passenger' and d.state in ('open','accepted','picked','delivered');
if n<2 or boarded<1 or boarded>n then raise exception 'Confirme pelo menos um embarque válido antes de iniciar'; end if;
insert into public.express_route_departures(route_id) values(p_id) on conflict do nothing;
end;$function$;
