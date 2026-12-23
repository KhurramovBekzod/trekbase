\pset pager off
\echo '===== PART 1: INNER JOIN keeps only rows that match on both sides ====='

\echo '--- every route with its region'
SELECT r.name AS route, rg.name AS region
FROM routes r
INNER JOIN regions rg ON rg.region_id = r.region_id
ORDER BY region, route;

\echo '--- six tables: who goes where, with which guide (July 2027)'
SELECT c.full_name AS customer, b.group_size, b.status, r.name AS route,
       rg.name AS region, g.full_name AS guide, t.start_date
FROM bookings b
JOIN customers c ON c.customer_id = b.customer_id
JOIN treks t ON t.trek_id = b.trek_id
JOIN routes r ON r.route_id = t.route_id
JOIN regions rg ON rg.region_id = r.region_id
JOIN guides g ON g.guide_id = t.guide_id
WHERE t.start_date BETWEEN '2027-07-01' AND '2027-07-31'
ORDER BY t.start_date, route, customer;

\echo '--- many-to-many: guides who speak German'
SELECT g.full_name
FROM guides g
JOIN guide_languages gl ON gl.guide_id = g.guide_id
JOIN languages l ON l.language_id = gl.language_id
WHERE l.name = 'German'
ORDER BY g.full_name;

\echo '===== PART 2: LEFT JOIN keeps every row of the left table ====='

\echo '--- number of treks for every guide, also guides with none'
SELECT g.full_name, COUNT(t.trek_id) AS treks
FROM guides g
LEFT JOIN treks t ON t.guide_id = g.guide_id
GROUP BY g.guide_id
ORDER BY treks DESC, g.full_name;

\echo '--- LEFT JOIN with IS NULL: customers who never booked'
SELECT c.full_name, c.email
FROM customers c
LEFT JOIN bookings b ON b.customer_id = c.customer_id
WHERE b.booking_id IS NULL
ORDER BY c.full_name;

\echo '--- LEFT JOIN with IS NULL: routes that were never scheduled'
SELECT r.name
FROM routes r
LEFT JOIN treks t ON t.route_id = r.route_id
WHERE t.trek_id IS NULL;

\echo '===== PART 3: RIGHT JOIN keeps every row of the right table ====='

\echo '--- speakers per language, also a language no guide speaks'
SELECT l.name AS language, COUNT(gl.guide_id) AS guides
FROM guide_languages gl
RIGHT JOIN languages l ON l.language_id = gl.language_id
GROUP BY l.language_id
ORDER BY guides DESC, language;

\echo '===== PART 4: FULL JOIN keeps unmatched rows from both sides ====='

\echo '--- per month: treks that start and bookings that were made, either can be missing'
SELECT COALESCE(s.month, m.month) AS month, s.treks_starting, m.bookings_made
FROM (SELECT TO_CHAR(start_date, 'YYYY-MM') AS month, COUNT(*) AS treks_starting
      FROM treks GROUP BY 1) s
FULL JOIN (SELECT TO_CHAR(booked_at, 'YYYY-MM') AS month, COUNT(*) AS bookings_made
           FROM bookings GROUP BY 1) m ON m.month = s.month
ORDER BY month;

\echo '===== PART 5: CROSS JOIN makes every combination ====='

\echo '--- every region with every difficulty: 0 shows a gap in what the company offers'
SELECT rg.name AS region, d.difficulty, COUNT(r.route_id) AS routes
FROM regions rg
CROSS JOIN (VALUES (1, 'easy'), (2, 'moderate'), (3, 'hard'), (4, 'expert')) AS d (level, difficulty)
LEFT JOIN routes r ON r.region_id = rg.region_id AND r.difficulty = d.difficulty
GROUP BY rg.name, d.level, d.difficulty
ORDER BY rg.name, d.level;

\echo '===== PART 6: SELF JOIN joins a table to itself ====='

\echo '--- every guide with their mentor'
SELECT g.full_name AS guide, g.certification_level, COALESCE(m.full_name, '(no mentor)') AS mentor
FROM guides g
LEFT JOIN guides m ON m.guide_id = g.mentor_id
ORDER BY mentor, guide;

\echo '--- pairs of treks that start on the same day, each pair shown once'
SELECT a.start_date, a.route_name AS first_trek, b.route_name AS second_trek
FROM trek_details a
JOIN trek_details b ON b.start_date = a.start_date AND a.trek_id < b.trek_id
ORDER BY a.start_date;
