\pset pager off
\echo '--- rows and a fingerprint of the content: the same fingerprint means exactly the same data'
SELECT 'bookings' AS table_name, COUNT(*) AS row_count, MD5(STRING_AGG(b::TEXT, ',' ORDER BY booking_id)) AS fingerprint FROM bookings b
UNION ALL
SELECT 'payments', COUNT(*), MD5(STRING_AGG(p::TEXT, ',' ORDER BY payment_id)) FROM payments p
UNION ALL
SELECT 'reviews', COUNT(*), MD5(STRING_AGG(r::TEXT, ',' ORDER BY booking_id)) FROM reviews r;
