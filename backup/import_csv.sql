\set ON_ERROR_STOP on
\pset pager off
\echo '===== PART 1: import clean files ====='

\echo '--- customers go straight into the table, the database gives each a new id'
\copy customers (full_name, email, phone, country, date_of_birth) FROM 'backup/import_files/new_customers.csv' WITH (FORMAT csv, HEADER true)

\echo '--- the bookings file has emails instead of ids, so it is loaded into a temporary table first'
CREATE TEMP TABLE import_bookings (customer_email TEXT, trek_id INTEGER, group_size INTEGER, status TEXT);
\copy import_bookings FROM 'backup/import_files/new_bookings.csv' WITH (FORMAT csv, HEADER true)

\echo '--- a join finds each customer id and the current price'
INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status)
SELECT i.trek_id, c.customer_id, i.group_size, t.price_per_person, i.status
FROM import_bookings i
JOIN customers c ON c.email = i.customer_email
JOIN treks t ON t.trek_id = i.trek_id;

\echo '--- the imported bookings'
SELECT customer_name, route_name, start_date, group_size, status, total_price
FROM booking_details WHERE customer_name LIKE '% Import' ORDER BY customer_name;

\echo '===== PART 2: a file with bad rows ====='

\echo '--- without ON_ERROR one bad value stops the whole file (EXPECTED ERROR)'
CREATE TEMP TABLE import_customers (
    line_number INTEGER, full_name TEXT, email TEXT, phone TEXT, country TEXT, date_of_birth DATE
);
\set ON_ERROR_STOP off
\copy import_customers FROM 'backup/import_files/customers_with_errors.csv' WITH (FORMAT csv, HEADER true)
\set ON_ERROR_STOP on
SELECT COUNT(*) AS rows_loaded FROM import_customers;

\echo '--- with ON_ERROR ignore the bad rows are skipped, LOG_VERBOSITY verbose names each one'
\copy import_customers FROM 'backup/import_files/customers_with_errors.csv' WITH (FORMAT csv, HEADER true, ON_ERROR ignore, LOG_VERBOSITY verbose)

\echo '--- the rows that were loaded'
SELECT * FROM import_customers ORDER BY line_number;

\echo '--- the rows that were skipped: load the file again as plain text and compare'
CREATE TEMP TABLE import_raw (
    line_number TEXT, full_name TEXT, email TEXT, phone TEXT, country TEXT, date_of_birth TEXT
);
\copy import_raw FROM 'backup/import_files/customers_with_errors.csv' WITH (FORMAT csv, HEADER true)
SELECT r.line_number, r.full_name, r.date_of_birth
FROM import_raw r
WHERE NOT EXISTS (SELECT 1 FROM import_customers i WHERE i.email = r.email)
ORDER BY r.full_name;

\echo '===== PART 3: ON_ERROR checks only data types, not our business rules ====='

\echo '--- find a wrong email and a customer we already have'
SELECT i.line_number, i.full_name, i.email,
       CASE WHEN i.email NOT LIKE '%_@_%' THEN 'email is not valid' ELSE 'email exists already' END AS problem
FROM import_customers i
WHERE i.email NOT LIKE '%_@_%' OR EXISTS (SELECT 1 FROM customers c WHERE c.email = i.email)
ORDER BY i.line_number;

\echo '--- insert only the good rows, ON CONFLICT skips the duplicate'
INSERT INTO customers (full_name, email, phone, country, date_of_birth)
SELECT full_name, email, phone, country, date_of_birth
FROM import_customers
WHERE email LIKE '%_@_%'
ORDER BY line_number
ON CONFLICT (email) DO NOTHING;

\echo '--- result: 3 customers from the clean file and 2 from the bad file'
SELECT full_name, email, country, date_of_birth
FROM customers WHERE full_name LIKE '% Import' ORDER BY full_name;

\echo '===== CLEAN UP: remove the imported rows so the script can be re-run ====='
BEGIN;
DELETE FROM bookings USING customers
WHERE customers.customer_id = bookings.customer_id AND customers.email LIKE '%.import@example.com';
DELETE FROM customers WHERE email LIKE '%.import@example.com';
COMMIT;
SELECT setval(pg_get_serial_sequence('customers', 'customer_id'), (SELECT MAX(customer_id) FROM customers)) AS customers,
       setval(pg_get_serial_sequence('bookings', 'booking_id'), (SELECT MAX(booking_id) FROM bookings)) AS bookings;
