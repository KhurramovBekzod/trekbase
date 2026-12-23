\pset pager off
\echo '===== DATA OPERATIONS: everything runs in one transaction and is undone at the end ====='
BEGIN;

\echo '===== PART 1: INSERT ====='

\echo '--- one row, columns with a DEFAULT are left out'
INSERT INTO customers (full_name, email, phone, country)
VALUES ('Asel Demo', 'asel.demo@example.com', '+996 700 111 901', 'Kyrgyzstan')
RETURNING full_name, email, date_of_birth;

\echo '--- several rows in one statement'
INSERT INTO customers (full_name, email, phone, country) VALUES
    ('Bakai Demo', 'bakai.demo@example.com', '+996 700 111 902', 'Kyrgyzstan'),
    ('Clara Demo', 'clara.demo@example.com', '+49 555 111 903', 'Germany'),
    ('David Demo', 'david.demo@example.com', '+1 555 111 904', 'United States');

\echo '--- INSERT ... SELECT: all four new customers book trek 40, status is pending by default'
INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price)
SELECT t.trek_id, c.customer_id, 1, t.price_per_person
FROM treks t CROSS JOIN customers c
WHERE t.trek_id = 40 AND c.full_name LIKE '% Demo'
RETURNING trek_id, group_size, agreed_price, status;

\echo '--- ON CONFLICT: the email exists already, so the phone is updated instead'
INSERT INTO customers (full_name, email, phone)
VALUES ('Asel Demo', 'asel.demo@example.com', '+996 700 999 999')
ON CONFLICT (email) DO UPDATE SET phone = EXCLUDED.phone
RETURNING full_name, email, phone;

\echo '===== PART 2: UPDATE ====='

\echo '--- one row'
UPDATE customers SET date_of_birth = '1998-04-12'
WHERE email = 'asel.demo@example.com'
RETURNING full_name, date_of_birth;

\echo '--- bulk update: 10 percent off every easy trek from 2027 on'
UPDATE treks t
SET price_per_person = ROUND(t.price_per_person * 0.90, 2)
FROM routes r
WHERE r.route_id = t.route_id AND r.difficulty = 'easy' AND t.start_date >= '2027-01-01'
RETURNING t.trek_id, r.name, t.price_per_person AS new_price;

\echo '--- old bookings keep the price that was agreed'
SELECT b.booking_id, b.agreed_price, t.price_per_person AS price_now
FROM bookings b JOIN treks t ON t.trek_id = b.trek_id
WHERE t.trek_id = 25 AND b.status <> 'cancelled'
ORDER BY b.booking_id;

\echo '===== PART 3: DELETE ====='

\echo '--- delete bookings using a condition on another table'
DELETE FROM bookings b
USING customers c
WHERE c.customer_id = b.customer_id AND c.full_name LIKE '% Demo';

\echo '--- then delete the customers themselves'
DELETE FROM customers WHERE full_name LIKE '% Demo';

\echo '--- ON DELETE CASCADE: deleting a guide also deletes the languages of that guide'
SELECT COUNT(*) AS languages_before FROM guide_languages WHERE guide_id = 11;
DELETE FROM guides WHERE guide_id = 11;
SELECT COUNT(*) AS languages_after FROM guide_languages WHERE guide_id = 11;

\echo '--- ON DELETE RESTRICT: a customer with bookings cannot be deleted (EXPECTED ERROR)'
SAVEPOINT before_error;
DELETE FROM customers WHERE customer_id = (SELECT MIN(customer_id) FROM bookings);
ROLLBACK TO SAVEPOINT before_error;

\echo '===== PART 4: bulk load through a temporary table ====='

\echo '--- 1000 generated rows in one INSERT'
CREATE TEMP TABLE newsletter (email TEXT, signed_up DATE) ON COMMIT DROP;
INSERT INTO newsletter
SELECT 'reader' || n || '@example.com', DATE '2026-01-01' + n % 365
FROM generate_series(1, 1000) AS n;

\echo '--- remove everyone who signed up before July'
DELETE FROM newsletter WHERE signed_up < '2026-07-01';
SELECT COUNT(*) AS rows_left, MIN(signed_up), MAX(signed_up) FROM newsletter;

\echo '===== PART 5: undo everything ====='
ROLLBACK;

\echo '--- the counters of identity columns are not rolled back, so set them again'
SELECT setval(pg_get_serial_sequence('customers', 'customer_id'), (SELECT MAX(customer_id) FROM customers)) AS customers,
       setval(pg_get_serial_sequence('bookings', 'booking_id'), (SELECT MAX(booking_id) FROM bookings)) AS bookings;

\echo '--- the original data is unchanged'
SELECT (SELECT COUNT(*) FROM customers) AS customers,
       (SELECT COUNT(*) FROM bookings) AS bookings,
       (SELECT COUNT(*) FROM guides) AS guides;

\echo '===== PART 6: export a query to CSV ====='

\echo '--- upcoming treks with free places, written to backup/exports/available_treks.csv'
\copy (SELECT trek_id, route_name, region_name, start_date, end_date, price_per_person, free_places FROM trek_details WHERE start_date > CURRENT_DATE AND free_places > 0 ORDER BY start_date, trek_id) TO 'backup/exports/available_treks.csv' WITH (FORMAT csv, HEADER true)
