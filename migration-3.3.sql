-- 3.3: taxa de R$ 1,50 para novos pedidos e administrador único.
-- Aplicar depois da versão 3.2. Valores de pedidos anteriores não são alterados.
begin;
alter table public.express_trip_fees drop constraint if exists express_trip_fees_amount_cents_check;
alter table public.express_trip_fees add constraint express_trip_fees_amount_cents_check check(amount_cents in (150,200));
alter table public.express_trip_fees alter column amount_cents set default 150;
-- Se houver mais de um administrador existente, a migração falha sem excluir contas.
create unique index if not exists express_single_admin on public.express_admins ((1));
alter table public.express_admins enable row level security;
revoke all on public.express_admins from public,anon,authenticated;
grant select on public.express_admins to authenticated;
commit;
-- O proprietário do projeto Supabase deve vincular exclusivamente o UUID da conta
-- do titular, após confirmar seu e-mail no painel Authentication > Users.
-- Exemplo (substitua pelo UUID real; não execute com o exemplo):
-- insert into public.express_admins(id) values ('UUID_DA_CONTA_DO_TITULAR'::uuid);
-- Nunca conceda permissões administrativas por cadastro de cliente ou motorista.
