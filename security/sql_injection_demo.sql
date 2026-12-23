\pset pager off
\echo '===== SQL INJECTION DEMO: everything runs in a transaction and is undone at the end ====='
BEGIN;

\echo '===== PART 1: how an UNSAFE program builds a query, by gluing text together ====='

\echo '--- a normal user types an email: 1 row, as expected'
\set input 'aida.asanova@example.com'
\set unsafe_query 'SELECT customer_id, full_name, email FROM customers WHERE email = \'' :input '\' ORDER BY customer_id LIMIT 5'
\echo :unsafe_query
:unsafe_query;

\echo '===== PART 2: DANGEROUS, the attacker types SQL instead of an email ====='

\echo '--- input: \' OR \'1\'=\'1     the condition is now always true, so other customers are shown (first 5)'
\set input '\' OR \'1\'=\'1'
\set unsafe_query 'SELECT customer_id, full_name, email FROM customers WHERE email = \'' :input '\' ORDER BY customer_id LIMIT 5'
\echo :unsafe_query
:unsafe_query;

\echo '--- input with UNION: the customer search now shows the private phone numbers of guides'
\set input '\' UNION SELECT guide_id, full_name, phone FROM guides --'
\set unsafe_query 'SELECT customer_id, full_name, email FROM customers WHERE email = \'' :input '\''
\echo :unsafe_query
:unsafe_query
;

\echo '--- input with a second command: a search box changes every price to 1 dollar'
\set input '\'; UPDATE treks SET price_per_person = 1; --'
\set unsafe_query 'SELECT customer_id, full_name, email FROM customers WHERE email = \'' :input '\''
\echo :unsafe_query
:unsafe_query
;
SELECT MIN(price_per_person) AS lowest_price, MAX(price_per_person) AS highest_price FROM treks;

\echo '===== PART 3: SAFE, the same search with PREPARE and EXECUTE ====='

\echo '--- the query is fixed first, $1 is a place for a value and can never become SQL'
PREPARE find_customer (TEXT) AS
SELECT customer_id, full_name, email FROM customers WHERE email = $1;

\echo '--- the normal user still gets 1 row'
EXECUTE find_customer ('aida.asanova@example.com');

\echo '--- the same three attacks now search for a strange email and find 0 rows'
EXECUTE find_customer (''' OR ''1''=''1');
EXECUTE find_customer (''' UNION SELECT guide_id, full_name, phone FROM guides --');
EXECUTE find_customer ('''; UPDATE treks SET price_per_person = 1; --');
DEALLOCATE find_customer;

\echo '===== PART 4: undo the attack ====='
ROLLBACK;
\echo '--- the real prices are back'
SELECT MIN(price_per_person) AS lowest_price, MAX(price_per_person) AS highest_price FROM treks;
