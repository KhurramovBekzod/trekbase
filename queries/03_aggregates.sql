\pset pager off
\echo '===== PART 1: COUNT, SUM, AVG, MIN, MAX ====='

\echo '--- one summary row for all treks'
SELECT COUNT(*) AS treks, SUM(capacity) AS total_places,
       ROUND(AVG(price_per_person), 2) AS average_price,
       MIN(price_per_person) AS cheapest, MAX(price_per_person) AS most_expensive
FROM treks;

\echo '--- COUNT(*) counts rows, COUNT(column) skips NULL, DISTINCT counts different values'
SELECT COUNT(*) AS customers, COUNT(country) AS with_country, COUNT(DISTINCT country) AS countries
FROM customers;

\echo '===== PART 2: GROUP BY ====='

\echo '--- bookings and people per status'
SELECT status, COUNT(*) AS bookings, SUM(group_size) AS people
FROM bookings
GROUP BY status
ORDER BY bookings DESC;

\echo '--- revenue per region, cancelled bookings left out'
SELECT rg.name AS region, COUNT(DISTINCT b.booking_id) AS paid_bookings, SUM(p.amount) AS revenue
FROM payments p
JOIN bookings b ON b.booking_id = p.booking_id
JOIN treks t ON t.trek_id = b.trek_id
JOIN routes r ON r.route_id = t.route_id
JOIN regions rg ON rg.region_id = r.region_id
WHERE b.status <> 'cancelled'
GROUP BY rg.name
ORDER BY revenue DESC;

\echo '--- grouping by several columns: all money received per quarter and method, cancelled bookings included'
SELECT EXTRACT(YEAR FROM paid_at) AS year, EXTRACT(QUARTER FROM paid_at) AS quarter,
       method, COUNT(*) AS payments, SUM(amount) AS total
FROM payments
GROUP BY year, quarter, method
ORDER BY year, quarter, method;

\echo '===== PART 3: HAVING filters groups, WHERE filters rows ====='

\echo '--- customers with at least 4 bookings that were not cancelled'
SELECT c.full_name, COUNT(*) AS bookings, SUM(b.group_size) AS people
FROM customers c
JOIN bookings b ON b.customer_id = c.customer_id
WHERE b.status <> 'cancelled'
GROUP BY c.customer_id
HAVING COUNT(*) >= 4
ORDER BY bookings DESC, c.full_name;

\echo '--- routes with at least 3 reviews and an average rating above 4'
SELECT r.name, COUNT(*) AS reviews, ROUND(AVG(rv.rating), 2) AS average_rating
FROM reviews rv
JOIN bookings b ON b.booking_id = rv.booking_id
JOIN treks t ON t.trek_id = b.trek_id
JOIN routes r ON r.route_id = t.route_id
GROUP BY r.route_id
HAVING COUNT(*) >= 3 AND AVG(rv.rating) > 4
ORDER BY average_rating DESC, r.name;

\echo '===== PART 4: STRING_AGG and ARRAY_AGG ====='

\echo '--- the languages of each guide in one cell'
SELECT g.full_name, STRING_AGG(l.name, ', ' ORDER BY l.name) AS languages
FROM guides g
JOIN guide_languages gl ON gl.guide_id = g.guide_id
JOIN languages l ON l.language_id = gl.language_id
GROUP BY g.guide_id
ORDER BY g.full_name;

\echo '--- the nights of each route as an array of hut names'
SELECT route_name, ARRAY_AGG(hut_name ORDER BY night_number) AS huts
FROM route_itinerary
GROUP BY route_id, route_name
ORDER BY route_name;

\echo '===== PART 5: FILTER ====='

\echo '--- three different counts for each region in one query'
SELECT region_name,
       COUNT(*) AS treks,
       COUNT(*) FILTER (WHERE start_date <= CURRENT_DATE) AS started,
       COUNT(*) FILTER (WHERE start_date > CURRENT_DATE) AS upcoming,
       COUNT(*) FILTER (WHERE free_places = 0) AS full_treks
FROM trek_details
GROUP BY region_name
ORDER BY region_name;

\echo '===== PART 6: ROLLUP adds subtotals ====='

\echo '--- treks per region and difficulty, with region totals and a grand total'
SELECT COALESCE(region_name, 'ALL REGIONS') AS region,
       COALESCE(difficulty, 'all levels') AS difficulty,
       COUNT(*) AS treks, SUM(taken_places) AS people
FROM trek_details
GROUP BY ROLLUP (region_name, difficulty)
ORDER BY region_name NULLS LAST, difficulty NULLS LAST;
