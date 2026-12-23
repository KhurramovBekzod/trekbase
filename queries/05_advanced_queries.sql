\pset pager off
\echo '===== PART 1: subqueries ====='

\echo '--- scalar subquery: treks that cost more than twice the average'
SELECT trek_id, route_name, price_per_person
FROM trek_details
WHERE price_per_person > 2 * (SELECT AVG(price_per_person) FROM treks)
ORDER BY price_per_person DESC, trek_id;

\echo '--- IN: customers who gave a rating of 1 or 2'
SELECT full_name, email
FROM customers
WHERE customer_id IN (SELECT b.customer_id
                      FROM bookings b JOIN reviews rv ON rv.booking_id = b.booking_id
                      WHERE rv.rating <= 2)
ORDER BY full_name;

\echo '--- correlated subquery: the longest route of each region'
SELECT rg.name AS region, r.name AS route, r.distance_km
FROM routes r
JOIN regions rg ON rg.region_id = r.region_id
WHERE r.distance_km = (SELECT MAX(r2.distance_km) FROM routes r2 WHERE r2.region_id = r.region_id)
ORDER BY r.distance_km DESC;

\echo '===== PART 2: EXISTS and NOT EXISTS ====='

\echo '--- EXISTS: guides who have at least one 5-star review'
SELECT g.full_name
FROM guides g
WHERE EXISTS (SELECT 1
              FROM treks t
              JOIN bookings b ON b.trek_id = t.trek_id
              JOIN reviews rv ON rv.booking_id = b.booking_id
              WHERE t.guide_id = g.guide_id AND rv.rating = 5)
ORDER BY g.full_name;

\echo '--- NOT EXISTS: upcoming treks without any active booking'
SELECT t.trek_id, t.route_name, t.start_date
FROM trek_details t
WHERE t.start_date > CURRENT_DATE
  AND NOT EXISTS (SELECT 1 FROM bookings b WHERE b.trek_id = t.trek_id AND b.status <> 'cancelled')
ORDER BY t.start_date;

\echo '===== PART 3: common table expressions (WITH) ====='

\echo '--- two steps: total spent per customer, then only those above the average'
WITH spending AS (
    SELECT b.customer_id, SUM(p.amount) AS spent
    FROM bookings b
    JOIN payments p ON p.booking_id = b.booking_id
    WHERE b.status <> 'cancelled'
    GROUP BY b.customer_id
), average AS (
    SELECT AVG(spent) AS avg_spent FROM spending
)
SELECT c.full_name, s.spent, ROUND(a.avg_spent, 2) AS average_customer
FROM spending s
JOIN customers c ON c.customer_id = s.customer_id
CROSS JOIN average a
WHERE s.spent > a.avg_spent
ORDER BY s.spent DESC
LIMIT 10;

\echo '===== PART 4: recursive CTE ====='

\echo '--- the mentor tree, from the top guides down'
WITH RECURSIVE mentor_tree AS (
    SELECT guide_id, full_name, 1 AS level, full_name AS path
    FROM guides
    WHERE mentor_id IS NULL
    UNION ALL
    SELECT g.guide_id, g.full_name, mt.level + 1, mt.path || ' > ' || g.full_name
    FROM guides g
    JOIN mentor_tree mt ON mt.guide_id = g.mentor_id
)
SELECT level, REPEAT('    ', level - 1) || full_name AS guide, path
FROM mentor_tree
ORDER BY path;

\echo '===== PART 5: window functions ====='

\echo '--- ROW_NUMBER, RANK and DENSE_RANK: see how they treat equal ratings'
SELECT full_name, average_rating, review_count,
       ROW_NUMBER() OVER (ORDER BY average_rating DESC, full_name) AS row_number,
       RANK() OVER (ORDER BY average_rating DESC) AS rank,
       DENSE_RANK() OVER (ORDER BY average_rating DESC) AS dense_rank
FROM guide_ratings
WHERE review_count > 0
ORDER BY row_number;

\echo '--- PARTITION BY: the 2 most expensive upcoming treks in each region'
SELECT region_name, position, route_name, start_date, price_per_person
FROM (SELECT region_name, route_name, start_date, price_per_person,
             ROW_NUMBER() OVER (PARTITION BY region_name
                                ORDER BY price_per_person DESC, start_date) AS position
      FROM trek_details
      WHERE start_date > CURRENT_DATE) ranked
WHERE position <= 2
ORDER BY region_name, position;

\echo '--- LAG and a running total: revenue per month in 2026, months without payments show 0'
WITH months AS (
    SELECT generate_series(TIMESTAMP '2026-01-01', '2026-12-01', '1 month') AS month
), monthly AS (
    SELECT m.month, COALESCE(SUM(p.amount), 0) AS revenue
    FROM months m
    LEFT JOIN (payments p JOIN bookings b ON b.booking_id = p.booking_id AND b.status <> 'cancelled')
           ON DATE_TRUNC('month', p.paid_at) = m.month
    GROUP BY m.month
)
SELECT TO_CHAR(month, 'YYYY-MM') AS month, revenue,
       LAG(revenue) OVER (ORDER BY month) AS previous_month,
       revenue - LAG(revenue) OVER (ORDER BY month) AS change,
       SUM(revenue) OVER (ORDER BY month) AS running_total
FROM monthly
ORDER BY month;

\echo '--- LEAD: how many days each guide rests until the next trek in 2027'
SELECT guide_name, route_name, start_date, end_date,
       LEAD(start_date) OVER (PARTITION BY guide_id ORDER BY start_date) AS next_start,
       LEAD(start_date) OVER (PARTITION BY guide_id ORDER BY start_date) - end_date - 1 AS free_days
FROM trek_details
WHERE start_date >= '2027-01-01'
ORDER BY guide_name, start_date;

\echo '--- share of the total: how much each region brings'
SELECT region_name, SUM(bd.paid_amount) AS revenue,
       ROUND(100 * SUM(bd.paid_amount) / SUM(SUM(bd.paid_amount)) OVER (), 1) AS percent_of_total
FROM booking_details bd
JOIN trek_details td ON td.trek_id = bd.trek_id
WHERE bd.status <> 'cancelled'
GROUP BY region_name
ORDER BY revenue DESC;

\echo '===== PART 6: UNION, INTERSECT and EXCEPT ====='

\echo '--- UNION: one contact list of active guides and customers who have a trek in January 2027'
SELECT full_name, email, 'guide' AS role FROM guides WHERE is_active AND guide_id IN
    (SELECT guide_id FROM treks WHERE start_date BETWEEN '2027-01-01' AND '2027-01-31')
UNION
SELECT customer_name, email, 'customer' FROM booking_details
WHERE status <> 'cancelled' AND start_date BETWEEN '2027-01-01' AND '2027-01-31'
ORDER BY role, full_name;

\echo '--- INTERSECT: customers who finished a trek and have booked an upcoming one'
SELECT customer_name, email FROM booking_details WHERE status = 'completed'
INTERSECT
SELECT customer_name, email FROM booking_details WHERE status IN ('pending', 'confirmed')
ORDER BY customer_name;

\echo '--- EXCEPT: customers who finished a trek but have not booked again'
SELECT customer_name, email FROM booking_details WHERE status = 'completed'
EXCEPT
SELECT customer_name, email FROM booking_details WHERE status IN ('pending', 'confirmed')
ORDER BY customer_name;

\echo '===== PART 7: pivot, rows become columns ====='

\echo '--- revenue per month (rows) and region (columns)'
SELECT TO_CHAR(p.paid_at, 'YYYY-MM') AS month,
       COALESCE(SUM(p.amount) FILTER (WHERE rg.name = 'Chui'), 0) AS chui,
       COALESCE(SUM(p.amount) FILTER (WHERE rg.name = 'Issyk-Kul'), 0) AS issyk_kul,
       COALESCE(SUM(p.amount) FILTER (WHERE rg.name = 'Naryn'), 0) AS naryn,
       COALESCE(SUM(p.amount) FILTER (WHERE rg.name = 'Osh'), 0) AS osh,
       COALESCE(SUM(p.amount) FILTER (WHERE rg.name = 'Talas'), 0) AS talas,
       COALESCE(SUM(p.amount) FILTER (WHERE rg.name = 'Jalal-Abad'), 0) AS jalal_abad,
       SUM(p.amount) AS total
FROM payments p
JOIN bookings b ON b.booking_id = p.booking_id
JOIN treks t ON t.trek_id = b.trek_id
JOIN routes r ON r.route_id = t.route_id
JOIN regions rg ON rg.region_id = r.region_id
WHERE b.status <> 'cancelled'
GROUP BY month
ORDER BY month;
