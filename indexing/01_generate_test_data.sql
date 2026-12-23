\set ON_ERROR_STOP on
\pset pager off
SET client_min_messages = warning;
\echo '===== TEST DATA: 300,000 bookings in a separate schema, the real tables are not touched ====='
DROP SCHEMA IF EXISTS indexing_demo CASCADE;
CREATE SCHEMA indexing_demo;

\echo '--- 50,000 customers'
CREATE TABLE indexing_demo.customers AS
SELECT n AS customer_id, 'Customer ' || n AS full_name, 'Customer' || n || '@Example.com' AS email
FROM generate_series(1, 50000) AS n;

\echo '--- 300,000 bookings, spread over 50,000 customers and 3 years'
CREATE TABLE indexing_demo.bookings AS
SELECT n::INTEGER AS booking_id,
       (1 + n * 7919 % 50000)::INTEGER AS customer_id,
       (1 + (n * 31 + n / 100) % 2000)::INTEGER AS trek_id,
       (1 + n % 4)::INTEGER AS group_size,
       CASE WHEN n % 100 < 80 THEN 'completed' WHEN n % 100 < 92 THEN 'cancelled'
            WHEN n % 100 < 99 THEN 'confirmed' ELSE 'pending' END AS status,
       TIMESTAMPTZ '2024-01-01' + n * 104729 % 1576800 * INTERVAL '1 minute' AS booked_at
FROM generate_series(1::BIGINT, 300000) AS n;

VACUUM ANALYZE indexing_demo.customers;
VACUUM ANALYZE indexing_demo.bookings;

\echo '--- rows per status'
SELECT status, COUNT(*) AS bookings, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS percent
FROM indexing_demo.bookings GROUP BY status ORDER BY bookings DESC;
