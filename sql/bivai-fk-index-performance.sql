-- BIVAI 5.50 Beta: database performance maintenance.
-- Applied in Supabase migration 20261205212630 (bivai_fk_index_performance).
-- Adds non-unique indexes only; no data or authorization changes.
set local lock_timeout = '2s';
set local statement_timeout = '30s';
create index if not exists express_deliveries_driver_id_fk_idx on public.express_deliveries (driver_id);
create index if not exists express_deliveries_owner_id_fk_idx on public.express_deliveries (owner_id);
create index if not exists express_driver_beta_approvals_approved_by_fk_idx on public.express_driver_beta_approvals (approved_by);
create index if not exists express_driver_reviews_reviewed_by_fk_idx on public.express_driver_reviews (reviewed_by);
create index if not exists express_favorite_drivers_driver_id_fk_idx on public.express_favorite_drivers (driver_id);
create index if not exists express_push_queue_device_id_fk_idx on public.express_push_queue (device_id);
create index if not exists express_reports_reporter_id_fk_idx on public.express_reports (reporter_id);
create index if not exists express_reviews_driver_id_fk_idx on public.express_reviews (driver_id);
create index if not exists express_reviews_owner_id_fk_idx on public.express_reviews (owner_id);
create index if not exists express_routes_owner_id_fk_idx on public.express_routes (owner_id);
create index if not exists express_suppliers_owner_id_fk_idx on public.express_suppliers (owner_id);
create index if not exists express_support_owner_id_fk_idx on public.express_support (owner_id);
create index if not exists express_trip_fees_owner_id_fk_idx on public.express_trip_fees (owner_id);
create index if not exists express_trip_fees_recorded_by_fk_idx on public.express_trip_fees (recorded_by);
create index if not exists express_urban_quotes_owner_id_fk_idx on public.express_urban_quotes (owner_id);
