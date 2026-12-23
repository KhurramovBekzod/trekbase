\set ON_ERROR_STOP on
\pset pager off
\echo '===== PART 1: export key tables to backup/exports ====='
\echo '--- customers, treks, bookings, payments'
\copy (SELECT * FROM customers ORDER BY customer_id) TO 'backup/exports/customers.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM treks ORDER BY trek_id) TO 'backup/exports/treks.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM bookings ORDER BY booking_id) TO 'backup/exports/bookings.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM payments ORDER BY payment_id) TO 'backup/exports/payments.csv' WITH (FORMAT csv, HEADER true)

\echo '===== PART 2: export reports ====='
\echo '--- occupancy of every upcoming trek'
\copy (SELECT trek_id, route_name, start_date, guide_name, capacity, taken_places, free_places, ROUND(100.0 * taken_places / capacity, 1) AS occupancy_percent FROM trek_details WHERE start_date > CURRENT_DATE ORDER BY start_date, trek_id) TO 'backup/exports/report_upcoming_occupancy.csv' WITH (FORMAT csv, HEADER true)

\echo '--- revenue per month, cancelled bookings left out'
\copy (SELECT TO_CHAR(p.paid_at, 'YYYY-MM') AS month, COUNT(*) AS payments, SUM(p.amount) AS revenue FROM payments p JOIN bookings b ON b.booking_id = p.booking_id WHERE b.status <> 'cancelled' GROUP BY 1 ORDER BY 1) TO 'backup/exports/report_monthly_revenue.csv' WITH (FORMAT csv, HEADER true)

\echo '--- bookings that still have to be paid'
\copy (SELECT booking_id, customer_name, email, route_name, start_date, status, total_price, paid_amount, amount_due FROM booking_details WHERE amount_due > 0 ORDER BY start_date, booking_id) TO 'backup/exports/report_unpaid_bookings.csv' WITH (FORMAT csv, HEADER true)
