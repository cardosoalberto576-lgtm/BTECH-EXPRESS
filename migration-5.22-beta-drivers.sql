begin;
create table public.express_driver_review_settings(id integer primary key check(id=1),beta_without_documents boolean not null default false);
insert into public.express_driver_review_settings(id,beta_without_documents) values(1,true);
alter table public.express_driver_review_settings enable row level security;
revoke all on public.express_driver_review_settings from public,anon,authenticated;
create table public.express_driver_beta_approvals(
 id uuid primary key references public.express_drivers(id) on delete cascade,
 approved_by uuid references auth.users(id) on delete set null,
 approved_at timestamptz not null default now()
);
alter table public.express_driver_beta_approvals enable row level security;
revoke all on public.express_driver_beta_approvals from public,anon,authenticated;
create function public.express_beta_approve_driver(p_owner uuid) returns void language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare p jsonb;
begin
 if auth.uid() is null or not exists(select 1 from public.express_admins where id=auth.uid()) then raise exception 'Acesso exclusivo da administração'; end if;
 if not exists(select 1 from public.express_driver_review_settings where id=1 and beta_without_documents) then raise exception 'Aprovação simplificada desativada';end if;
 select data into p from public.express_profiles where id=p_owner for update;
 if not found or p->>'role' is distinct from 'motorista' or length(trim(coalesce(p->>'name','')))<3 or length(trim(coalesce(p->>'city','')))<1 or length(trim(coalesce(p->>'vehicle','')))<2 or length(trim(coalesce(p->>'plate','')))<1 or regexp_replace(coalesce(p->>'phone',''),'[^0-9]','','g') !~ '^(55)?[0-9]{10,11}$' then raise exception 'Confira nome, WhatsApp, município, veículo e placa no perfil';end if;
 if exists(select 1 from public.express_drivers where id=p_owner) then return; end if;
 insert into public.express_drivers(id) values(p_owner);
 insert into public.express_driver_beta_approvals(id,approved_by) values(p_owner,auth.uid());
end$$;
revoke all on function public.express_beta_approve_driver(uuid) from public,anon,authenticated;
grant execute on function public.express_beta_approve_driver(uuid) to authenticated;
-- Keep the entire document workflow and files; block new uploads/submissions during beta.
revoke execute on function public.express_review_begin(),public.express_review_submit() from authenticated;
create or replace function public.express_docs_editable(p_name text) returns boolean language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare s text;
begin
 if exists(select 1 from public.express_driver_review_settings where id=1 and beta_without_documents) then return false;end if;
 if auth.uid() is null or p_name not in (auth.uid()::text||'/selfie.jpg',auth.uid()::text||'/cnh-front.jpg',auth.uid()::text||'/cnh-back.jpg',auth.uid()::text||'/crlv.jpg',auth.uid()::text||'/vehicle.jpg') then return false;end if;
 select status into s from public.express_driver_reviews where owner_id=auth.uid() for share;
 return coalesce(s in ('draft','changes'),false);
end$$;
commit;