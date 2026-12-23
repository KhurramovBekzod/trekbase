\pset pager off
\echo '===== BOOKING TRANSACTION: booking and payment are saved together or not at all ====='

\echo '--- before: trek 32 has 2 free places'
SELECT trek_id, route_name, start_date, capacity, taken_places, free_places, price_per_person
FROM trek_details WHERE trek_id = 32;

\echo '===== STEP 1: start the transaction and lock the trek ====='
BEGIN;

\echo '--- FOR UPDATE: any other booking for this trek now has to wait for us'
SELECT trek_id, capacity, price_per_person FROM treks WHERE trek_id = 32 FOR UPDATE;

\echo '===== STEP 2: check the free places after the lock ====='
SELECT free_places, free_places >= 2 AS enough_for_2 FROM trek_details WHERE trek_id = 32;

\echo '===== STEP 3: find or create the customer ====='
INSERT INTO customers (full_name, email, phone)
VALUES ('Tilek Demo', 'tilek.demo@example.com', '+996 700 222 901')
ON CONFLICT (email) DO NOTHING;
SELECT customer_id AS new_customer FROM customers WHERE email = 'tilek.demo@example.com' \gset

\echo '===== STEP 4: insert the booking and the full payment ====='
INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status)
SELECT trek_id, :new_customer, 2, price_per_person, 'confirmed' FROM treks WHERE trek_id = 32
RETURNING booking_id AS new_booking \gset
INSERT INTO payments (booking_id, amount, method)
SELECT booking_id, group_size * agreed_price, 'card' FROM bookings WHERE booking_id = :new_booking;

\echo '===== STEP 5: COMMIT makes everything permanent ====='
COMMIT;

\echo '--- after: the booking is paid and the trek is full'
SELECT customer_name, route_name, group_size, status, total_price, paid_amount, amount_due
FROM booking_details WHERE booking_id = :new_booking;
SELECT trek_id, capacity, taken_places, free_places FROM trek_details WHERE trek_id = 32;

\echo '===== STEP 6: one more person tries to book ====='

\echo '--- the trigger rejects it (EXPECTED ERROR)'
INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price) VALUES (32, 1, 1, 360);

\echo '===== CLEAN UP: remove the demo rows so the script can be re-run ====='
BEGIN;
DELETE FROM payments WHERE booking_id = :new_booking;
DELETE FROM bookings WHERE booking_id = :new_booking;
DELETE FROM customers WHERE customer_id = :new_customer;
COMMIT;
SELECT setval(pg_get_serial_sequence('customers', 'customer_id'), (SELECT MAX(customer_id) FROM customers)) AS customers,
       setval(pg_get_serial_sequence('bookings', 'booking_id'), (SELECT MAX(booking_id) FROM bookings)) AS bookings,
       setval(pg_get_serial_sequence('payments', 'payment_id'), (SELECT MAX(payment_id) FROM payments)) AS payments;
