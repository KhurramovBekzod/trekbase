\set ON_ERROR_STOP on
\pset pager off
SET client_min_messages = warning;
SET search_path = indexing_demo;
\echo '===== INDEXING DEMO: the same query before and after CREATE INDEX (run 01_generate_test_data.sql first) ====='

\echo '--- parallel workers are switched off for this session, so the plans are easy to compare'
SET max_parallel_workers_per_gather = 0;
DROP INDEX IF EXISTS demo_customer, demo_booked_at, demo_pending, demo_lower_email, demo_status;

\echo '===== PART 1: find a few rows by a foreign key ====='
\echo '--- BEFORE: Seq Scan reads all 300,000 rows'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings WHERE customer_id = 4242;
CREATE INDEX demo_customer ON bookings (customer_id);
\echo '--- AFTER: the index leads straight to the 6 rows'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings WHERE customer_id = 4242;

\echo '===== PART 2: newest rows, ORDER BY with LIMIT ====='
\echo '--- BEFORE: read everything, then sort'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings ORDER BY booked_at DESC LIMIT 10;
CREATE INDEX demo_booked_at ON bookings (booked_at);
\echo '--- AFTER: the index is already sorted, so it is read backwards and no sort is needed'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings ORDER BY booked_at DESC LIMIT 10;

\echo '===== PART 3: partial index, only the 1 percent we look for ====='
\echo '--- BEFORE'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings WHERE status = 'pending' AND trek_id = 1070;
CREATE INDEX demo_pending ON bookings (trek_id) WHERE status = 'pending';
\echo '--- AFTER'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings WHERE status = 'pending' AND trek_id = 1070;

\echo '===== PART 4: expression index, search an email in any letter case ====='
\echo '--- BEFORE'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM customers WHERE lower(email) = 'customer777@example.com';
CREATE INDEX demo_lower_email ON customers (lower(email));
ANALYZE customers;
\echo '--- AFTER'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM customers WHERE lower(email) = 'customer777@example.com';

\echo '===== PART 5: an index that does not help ====='
CREATE INDEX demo_status ON bookings (status);
\echo '--- 80 percent of the rows match, so PostgreSQL ignores the index and still uses a Seq Scan'
EXPLAIN (ANALYZE, BUFFERS OFF) SELECT * FROM bookings WHERE status = 'completed';
DROP INDEX demo_status;

\echo '===== PART 6: the price of indexes, space and slower writes ====='
\echo '--- size of the table and of each index'
SELECT relname AS name, CASE relkind WHEN 'r' THEN 'table' ELSE 'index' END AS type,
       pg_size_pretty(pg_relation_size(oid)) AS size
FROM pg_class
WHERE relnamespace = 'indexing_demo'::regnamespace AND relname IN ('bookings', 'demo_customer', 'demo_booked_at', 'demo_pending')
ORDER BY pg_relation_size(oid) DESC;

\echo '--- insert 50,000 rows with the 3 indexes in place, then undo'
BEGIN;
EXPLAIN (ANALYZE, BUFFERS OFF, COSTS OFF) INSERT INTO bookings
SELECT 300000 + n, 1 + n * 7 % 50000, 1 + n % 2000, 1, 'pending', now() - n * INTERVAL '1 minute' FROM generate_series(1, 50000) n;
ROLLBACK;

\echo '--- the same insert without indexes, then undo'
BEGIN;
DROP INDEX demo_customer, demo_booked_at, demo_pending;
EXPLAIN (ANALYZE, BUFFERS OFF, COSTS OFF) INSERT INTO bookings
SELECT 300000 + n, 1 + n * 7 % 50000, 1 + n % 2000, 1, 'pending', now() - n * INTERVAL '1 minute' FROM generate_series(1, 50000) n;
ROLLBACK;
VACUUM bookings;
