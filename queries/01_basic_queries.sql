\pset pager off
\echo '===== PART 1: SELECT and ORDER BY ====='

\echo '--- all regions'
SELECT * FROM regions;

\echo '--- chosen columns, longest routes first, then by name'
SELECT name, difficulty, duration_days, distance_km
FROM routes
ORDER BY duration_days DESC, name;

\echo '--- calculated column with an alias: average km per day'
SELECT name, distance_km, duration_days, ROUND(distance_km / duration_days, 1) AS km_per_day
FROM routes
ORDER BY km_per_day DESC
LIMIT 5;

\echo '--- DISTINCT: every country our customers come from, once'
SELECT DISTINCT country FROM customers WHERE country IS NOT NULL ORDER BY country;

\echo '===== PART 2: WHERE with AND, OR, NOT ====='

\echo '--- moderate or hard routes of at most 4 days'
SELECT name, difficulty, duration_days
FROM routes
WHERE (difficulty = 'moderate' OR difficulty = 'hard') AND duration_days <= 4
ORDER BY name;

\echo '--- guides who no longer work for the company (BOOLEAN)'
SELECT full_name, hire_date FROM guides WHERE NOT is_active;

\echo '===== PART 3: LIMIT and OFFSET ====='

\echo '--- the 5 cheapest upcoming treks'
SELECT trek_id, start_date, price_per_person
FROM treks
WHERE start_date > CURRENT_DATE
ORDER BY price_per_person, start_date
LIMIT 5;

\echo '--- page 2 of the customer list, 5 per page'
SELECT customer_id, full_name FROM customers ORDER BY full_name LIMIT 5 OFFSET 5;

\echo '===== PART 4: LIKE, ILIKE and regular expressions ====='

\echo '--- LIKE is case-sensitive: huts ending in Camp'
SELECT name FROM huts WHERE name LIKE '%Camp' ORDER BY name;

\echo '--- ILIKE ignores case: routes containing kul'
SELECT name FROM routes WHERE name ILIKE '%kul%' ORDER BY name;

\echo '--- regex ~ : customers whose surname ends in ov or ova'
SELECT full_name FROM customers WHERE full_name ~ 'ova?$' ORDER BY full_name;

\echo '--- regex ~* ignores case: names starting with A, B or C'
SELECT full_name FROM customers WHERE full_name ~* '^[a-c]' ORDER BY full_name;

\echo '===== PART 5: IN and BETWEEN ====='

\echo '--- customers from three countries'
SELECT full_name, country
FROM customers
WHERE country IN ('Germany', 'France', 'Poland')
ORDER BY country, full_name;

\echo '--- treks starting in July 2027 (BETWEEN includes both ends)'
SELECT trek_id, start_date, capacity
FROM treks
WHERE start_date BETWEEN '2027-07-01' AND '2027-07-31'
ORDER BY start_date;

\echo '===== PART 6: NULL ====='

\echo '--- customers with an unknown country: use IS NULL, never = NULL'
SELECT full_name, country FROM customers WHERE country IS NULL;

\echo '--- the same search with = NULL finds nothing, because NULL is unknown'
SELECT COUNT(*) AS found FROM customers WHERE country = NULL;

\echo '--- COALESCE replaces NULL with a readable value'
SELECT full_name, COALESCE(country, 'not given') AS country
FROM customers
ORDER BY customers.country NULLS FIRST, full_name
LIMIT 6;

\echo '===== PART 7: CASE ====='

\echo '--- give every hut a height label'
SELECT name, altitude_m,
       CASE WHEN altitude_m >= 3500 THEN 'very high'
            WHEN altitude_m >= 2500 THEN 'high'
            ELSE 'valley' END AS height_label
FROM huts
ORDER BY altitude_m DESC, name;

\echo '--- CASE in ORDER BY: sort difficulty by meaning, not by alphabet'
SELECT name, difficulty
FROM routes
ORDER BY CASE difficulty WHEN 'easy' THEN 1 WHEN 'moderate' THEN 2 WHEN 'hard' THEN 3 ELSE 4 END, name;

\echo '===== PART 8: dates ====='

\echo '--- years each guide has worked here'
SELECT full_name, hire_date, EXTRACT(YEAR FROM AGE(CURRENT_DATE, hire_date)) AS full_years
FROM guides
ORDER BY hire_date;
