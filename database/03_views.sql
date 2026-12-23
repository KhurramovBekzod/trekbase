\set ON_ERROR_STOP on
SET client_min_messages = warning;
\echo '===== VIEWS: calculated values that are not stored in tables ====='
DROP VIEW IF EXISTS trek_details, booking_details, guide_ratings, route_itinerary;

\echo '--- trek_details: end date, places taken and free places of every trek'
CREATE VIEW trek_details AS
SELECT t.trek_id, t.start_date, t.start_date + r.duration_days - 1 AS end_date,
       t.price_per_person, t.capacity,
       COALESCE(b.taken, 0) AS taken_places,
       t.capacity - COALESCE(b.taken, 0) AS free_places,
       r.route_id, r.name AS route_name, r.difficulty, r.duration_days,
       rg.region_id, rg.name AS region_name,
       g.guide_id, g.full_name AS guide_name
FROM treks t
JOIN routes r ON r.route_id = t.route_id
JOIN regions rg ON rg.region_id = r.region_id
JOIN guides g ON g.guide_id = t.guide_id
LEFT JOIN (
    SELECT trek_id, SUM(group_size) AS taken
    FROM bookings
    WHERE status <> 'cancelled'
    GROUP BY trek_id
) b ON b.trek_id = t.trek_id;

\echo '--- booking_details: total, paid and still to pay for every booking'
CREATE VIEW booking_details AS
SELECT b.booking_id, b.status, b.group_size, b.agreed_price, b.booked_at,
       b.group_size * b.agreed_price AS total_price,
       COALESCE(p.paid, 0) AS paid_amount,
       CASE WHEN b.status = 'cancelled' THEN 0
            ELSE b.group_size * b.agreed_price - COALESCE(p.paid, 0) END AS amount_due,
       c.customer_id, c.full_name AS customer_name, c.email,
       t.trek_id, t.start_date, r.name AS route_name
FROM bookings b
JOIN customers c ON c.customer_id = b.customer_id
JOIN treks t ON t.trek_id = b.trek_id
JOIN routes r ON r.route_id = t.route_id
LEFT JOIN (
    SELECT booking_id, SUM(amount) AS paid
    FROM payments
    GROUP BY booking_id
) p ON p.booking_id = b.booking_id;

\echo '--- guide_ratings: average rating of every guide, also guides without reviews'
CREATE VIEW guide_ratings AS
SELECT g.guide_id, g.full_name, g.certification_level, g.is_active,
       COUNT(rv.booking_id) AS review_count,
       ROUND(AVG(rv.rating), 2) AS average_rating
FROM guides g
LEFT JOIN treks t ON t.guide_id = g.guide_id
LEFT JOIN bookings b ON b.trek_id = t.trek_id
LEFT JOIN reviews rv ON rv.booking_id = b.booking_id
GROUP BY g.guide_id;

\echo '--- route_itinerary: the hut for every night of every route'
CREATE VIEW route_itinerary AS
SELECT rh.route_id, r.name AS route_name, rh.night_number,
       h.hut_id, h.name AS hut_name, h.altitude_m, h.beds
FROM route_huts rh
JOIN routes r ON r.route_id = rh.route_id
JOIN huts h ON h.hut_id = rh.hut_id;

\dv
