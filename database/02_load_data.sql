\set ON_ERROR_STOP on
\echo '===== LOAD DATA, PART 1: empty all tables so the script can be re-run ====='
TRUNCATE regions, routes, huts, route_huts, guides, languages,
    guide_languages, customers, treks, bookings, payments, reviews RESTART IDENTITY;

\echo '===== LOAD DATA, PART 2: \\copy one CSV file per table, parents first ====='
\echo '--- regions'
\copy regions (region_id, name) FROM 'database/data/regions.csv' WITH (FORMAT csv, HEADER true)
\echo '--- routes'
\copy routes (route_id, region_id, name, difficulty, duration_days, distance_km, max_altitude_m, description) FROM 'database/data/routes.csv' WITH (FORMAT csv, HEADER true)
\echo '--- huts'
\copy huts (hut_id, name, altitude_m, beds) FROM 'database/data/huts.csv' WITH (FORMAT csv, HEADER true)
\echo '--- route_huts'
\copy route_huts (route_id, night_number, hut_id) FROM 'database/data/route_huts.csv' WITH (FORMAT csv, HEADER true)
\echo '--- guides'
\copy guides (guide_id, full_name, phone, email, certification_level, hire_date, is_active, mentor_id) FROM 'database/data/guides.csv' WITH (FORMAT csv, HEADER true)
\echo '--- languages'
\copy languages (language_id, name) FROM 'database/data/languages.csv' WITH (FORMAT csv, HEADER true)
\echo '--- guide_languages'
\copy guide_languages (guide_id, language_id) FROM 'database/data/guide_languages.csv' WITH (FORMAT csv, HEADER true)
\echo '--- customers'
\copy customers (customer_id, full_name, email, phone, country, date_of_birth) FROM 'database/data/customers.csv' WITH (FORMAT csv, HEADER true)
\echo '--- treks'
\copy treks (trek_id, route_id, guide_id, start_date, price_per_person, capacity) FROM 'database/data/treks.csv' WITH (FORMAT csv, HEADER true)
\echo '--- bookings'
\copy bookings (booking_id, trek_id, customer_id, group_size, agreed_price, status, booked_at) FROM 'database/data/bookings.csv' WITH (FORMAT csv, HEADER true)
\echo '--- payments'
\copy payments (payment_id, booking_id, amount, method, paid_at) FROM 'database/data/payments.csv' WITH (FORMAT csv, HEADER true)
\echo '--- reviews'
\copy reviews (booking_id, rating, comment, created_at) FROM 'database/data/reviews.csv' WITH (FORMAT csv, HEADER true)

\echo '===== LOAD DATA, PART 3: move each identity counter past the loaded ids ====='
SELECT setval(pg_get_serial_sequence('regions', 'region_id'), (SELECT MAX(region_id) FROM regions)) AS regions,
       setval(pg_get_serial_sequence('routes', 'route_id'), (SELECT MAX(route_id) FROM routes)) AS routes,
       setval(pg_get_serial_sequence('huts', 'hut_id'), (SELECT MAX(hut_id) FROM huts)) AS huts,
       setval(pg_get_serial_sequence('guides', 'guide_id'), (SELECT MAX(guide_id) FROM guides)) AS guides,
       setval(pg_get_serial_sequence('languages', 'language_id'), (SELECT MAX(language_id) FROM languages)) AS languages,
       setval(pg_get_serial_sequence('customers', 'customer_id'), (SELECT MAX(customer_id) FROM customers)) AS customers,
       setval(pg_get_serial_sequence('treks', 'trek_id'), (SELECT MAX(trek_id) FROM treks)) AS treks,
       setval(pg_get_serial_sequence('bookings', 'booking_id'), (SELECT MAX(booking_id) FROM bookings)) AS bookings,
       setval(pg_get_serial_sequence('payments', 'payment_id'), (SELECT MAX(payment_id) FROM payments)) AS payments;

\echo '===== LOAD DATA, PART 4: rows per table ====='
SELECT 'regions' AS table_name, COUNT(*) AS row_count FROM regions
UNION ALL SELECT 'routes' AS table_name, COUNT(*) AS row_count FROM routes
UNION ALL SELECT 'huts' AS table_name, COUNT(*) AS row_count FROM huts
UNION ALL SELECT 'route_huts' AS table_name, COUNT(*) AS row_count FROM route_huts
UNION ALL SELECT 'guides' AS table_name, COUNT(*) AS row_count FROM guides
UNION ALL SELECT 'languages' AS table_name, COUNT(*) AS row_count FROM languages
UNION ALL SELECT 'guide_languages' AS table_name, COUNT(*) AS row_count FROM guide_languages
UNION ALL SELECT 'customers' AS table_name, COUNT(*) AS row_count FROM customers
UNION ALL SELECT 'treks' AS table_name, COUNT(*) AS row_count FROM treks
UNION ALL SELECT 'bookings' AS table_name, COUNT(*) AS row_count FROM bookings
UNION ALL SELECT 'payments' AS table_name, COUNT(*) AS row_count FROM payments
UNION ALL SELECT 'reviews' AS table_name, COUNT(*) AS row_count FROM reviews;

ANALYZE;
