\set ON_ERROR_STOP on
SET client_min_messages = warning;
\echo '===== INDEXES: PostgreSQL indexes primary keys and UNIQUE columns, but not foreign keys ====='

\echo '--- foreign key columns used in joins'
CREATE INDEX IF NOT EXISTS idx_routes_region_id ON routes (region_id);
CREATE INDEX IF NOT EXISTS idx_route_huts_hut_id ON route_huts (hut_id);
CREATE INDEX IF NOT EXISTS idx_guides_mentor_id ON guides (mentor_id);
CREATE INDEX IF NOT EXISTS idx_guide_languages_language_id ON guide_languages (language_id);
CREATE INDEX IF NOT EXISTS idx_treks_route_id ON treks (route_id);
CREATE INDEX IF NOT EXISTS idx_bookings_trek_id ON bookings (trek_id);
CREATE INDEX IF NOT EXISTS idx_bookings_customer_id ON bookings (customer_id);
CREATE INDEX IF NOT EXISTS idx_payments_booking_id ON payments (booking_id);

\echo '--- date column used to find upcoming treks'
CREATE INDEX IF NOT EXISTS idx_treks_start_date ON treks (start_date);

\di
