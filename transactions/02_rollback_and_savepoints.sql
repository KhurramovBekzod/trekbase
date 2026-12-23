\pset pager off
\echo '===== PART 1: ROLLBACK undoes everything since BEGIN ====='

\echo '--- before'
SELECT status, COUNT(*) FROM bookings WHERE trek_id = 23 GROUP BY status ORDER BY status;

BEGIN;
\echo '--- a mistake: every booking of trek 23 is cancelled'
UPDATE bookings SET status = 'cancelled' WHERE trek_id = 23;
SELECT status, COUNT(*) FROM bookings WHERE trek_id = 23 GROUP BY status ORDER BY status;
ROLLBACK;

\echo '--- after ROLLBACK: nothing changed'
SELECT status, COUNT(*) FROM bookings WHERE trek_id = 23 GROUP BY status ORDER BY status;

\echo '===== PART 2: atomicity, one error cancels the whole transaction ====='
BEGIN;
\echo '--- the booking itself is fine'
INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status)
VALUES (40, 1, 2, 225, 'confirmed') RETURNING trek_id, group_size, status;

\echo '--- the payment has a wrong method (EXPECTED ERROR)'
INSERT INTO payments (booking_id, amount, method)
VALUES (currval(pg_get_serial_sequence('bookings', 'booking_id')), 450, 'bitcoin');

\echo '--- now PostgreSQL refuses every command until the transaction ends (EXPECTED ERROR)'
SELECT COUNT(*) FROM bookings;

\echo '--- even COMMIT answers ROLLBACK, because the transaction has failed'
COMMIT;

\echo '--- no booking without a payment was left behind'
SELECT COUNT(*) AS bookings_on_trek_40 FROM bookings WHERE trek_id = 40;

\echo '===== PART 3: SAVEPOINT, undo only a part ====='
BEGIN;
INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status)
VALUES (40, 1, 2, 225, 'confirmed') RETURNING trek_id, group_size, status;
SAVEPOINT booking_saved;

\echo '--- the same wrong payment (EXPECTED ERROR)'
INSERT INTO payments (booking_id, amount, method)
VALUES (currval(pg_get_serial_sequence('bookings', 'booking_id')), 450, 'bitcoin');

\echo '--- go back to the savepoint: the booking is still there'
ROLLBACK TO SAVEPOINT booking_saved;
SELECT COUNT(*) AS bookings_on_trek_40 FROM bookings WHERE trek_id = 40;

\echo '--- try again with a correct method'
INSERT INTO payments (booking_id, amount, method)
VALUES (currval(pg_get_serial_sequence('bookings', 'booking_id')), 450, 'card')
RETURNING amount, method;

\echo '--- both rows are ready, a real transaction would COMMIT here'
SELECT customer_name, route_name, total_price, paid_amount, amount_due
FROM booking_details WHERE trek_id = 40;

\echo '--- this is only a demo, so we undo it'
ROLLBACK;
SELECT COUNT(*) AS bookings_on_trek_40 FROM bookings WHERE trek_id = 40;

\echo '--- the counters of identity columns are not rolled back, so set them again'
SELECT setval(pg_get_serial_sequence('bookings', 'booking_id'), (SELECT MAX(booking_id) FROM bookings)) AS bookings,
       setval(pg_get_serial_sequence('payments', 'payment_id'), (SELECT MAX(payment_id) FROM payments)) AS payments;
