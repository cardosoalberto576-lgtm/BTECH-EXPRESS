-- 5.11 beta: confirmação pelo motorista, sem exigir PIN. Preserva códigos históricos.
create or replace function public.express_boarding_create() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin return new; end; $$;
create or replace function public.express_boarding_guard() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
if new.state='picked' and old.state='accepted' and old.data->>'kind'='passenger' then
 if auth.uid() is null or old.driver_id is distinct from auth.uid() or not exists(select 1 from public.express_drivers where id=auth.uid()) then raise exception 'Apenas o motorista aprovado responsável pode confirmar embarque'; end if;
 if old.data->>'fareFlow'='true' and coalesce(old.data->>'fareConfirmed','false')<>'true' then raise exception 'Aguarde a confirmação do valor'; end if;
end if;
return new; end; $$;
create or replace function public.express_start_lotacao(p_id text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare r public.express_routes%rowtype; n integer; boarded bigint; reserved bigint;
begin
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
end;$$;
revoke all on function public.express_boarding_create(),public.express_boarding_guard() from public,anon,authenticated;
revoke all on function public.express_start_lotacao(text) from public,anon,authenticated;
grant execute on function public.express_start_lotacao(text) to authenticated;
