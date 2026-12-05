create table public.express_trip_messages (
 id uuid primary key,
 request_id text not null references public.express_deliveries(id),
 sender_id uuid not null default auth.uid(),
 body text not null check (char_length(btrim(body)) between 1 and 500),
 created_at timestamptz not null default now()
);
alter table public.express_trip_messages enable row level security;
revoke all on public.express_trip_messages from public, anon, authenticated;
grant select on public.express_trip_messages to authenticated;
grant insert (id,request_id,body) on public.express_trip_messages to authenticated;
create index express_trip_messages_request_time on public.express_trip_messages(request_id,created_at desc,id);
create policy trip_message_read on public.express_trip_messages for select to authenticated
using (exists (select 1 from public.express_deliveries d where d.id=request_id and d.driver_id is not null and d.state in ('accepted','picked') and ((select auth.uid())=d.owner_id or (select auth.uid())=d.driver_id)));
create policy trip_message_send on public.express_trip_messages for insert to authenticated
with check (sender_id=(select auth.uid()) and exists (select 1 from public.express_deliveries d where d.id=request_id and d.driver_id is not null and d.state in ('accepted','picked') and ((select auth.uid())=d.owner_id or (select auth.uid())=d.driver_id)));
