\pset pager off
-- \! starts a second psql, which is a real second session. This makes sure it is found.
\getenv old_path PATH
\set new_path 'C:\\Program Files\\PostgreSQL\\18\\bin;' :old_path
\setenv PATH :new_path

\echo '===== ISOLATION LEVELS: this window is session A, every line marked B runs in a second session ====='
SHOW default_transaction_isolation;

\echo '===== PART 1: no dirty reads, B never sees uncommitted changes ====='
BEGIN;
UPDATE treks SET price_per_person = 999 WHERE trek_id = 40;
\echo '--- A sees its own new price'
SELECT price_per_person AS a_sees FROM treks WHERE trek_id = 40;
\echo '--- B still sees the old price, because A did not commit'
\! psql -w -X -h localhost -U postgres -d trekbase -c "SELECT price_per_person AS b_sees FROM treks WHERE trek_id = 40"
ROLLBACK;

\echo '===== PART 2: READ COMMITTED, the same query can give two answers ====='
BEGIN ISOLATION LEVEL READ COMMITTED;
\echo '--- A reads the price'
SELECT price_per_person AS first_read FROM treks WHERE trek_id = 40;
\echo '--- B changes the price to 250 and commits'
\! psql -w -X -h localhost -U postgres -d trekbase -c "UPDATE treks SET price_per_person = 250 WHERE trek_id = 40"
\echo '--- A reads again in the same transaction: the value changed (non-repeatable read)'
SELECT price_per_person AS second_read FROM treks WHERE trek_id = 40;
COMMIT;
UPDATE treks SET price_per_person = 225 WHERE trek_id = 40;

\echo '===== PART 3: REPEATABLE READ, one snapshot for the whole transaction ====='
BEGIN ISOLATION LEVEL REPEATABLE READ;
\echo '--- A reads the price'
SELECT price_per_person AS first_read FROM treks WHERE trek_id = 40;
\echo '--- B changes the price to 250 and commits'
\! psql -w -X -h localhost -U postgres -d trekbase -c "UPDATE treks SET price_per_person = 250 WHERE trek_id = 40"
\echo '--- A reads again: still the old value'
SELECT price_per_person AS second_read FROM treks WHERE trek_id = 40;
\echo '--- A may not overwrite a row that B changed after the snapshot (EXPECTED ERROR)'
UPDATE treks SET price_per_person = price_per_person + 10 WHERE trek_id = 40;
ROLLBACK;
UPDATE treks SET price_per_person = 225 WHERE trek_id = 40;

\echo '===== PART 4: write skew, a problem REPEATABLE READ does not stop ====='
\echo '--- company rule for this demo: at least one master guide must stay active'
BEGIN ISOLATION LEVEL REPEATABLE READ;
\echo '--- A counts 2 active masters, so removing one looks safe'
SELECT COUNT(*) AS active_masters FROM guides WHERE certification_level = 'master' AND is_active;
\echo '--- B also counts 2, removes Gulnara and commits'
\! psql -w -X -h localhost -U postgres -d trekbase -c "BEGIN ISOLATION LEVEL REPEATABLE READ" -c "SELECT COUNT(*) AS active_masters FROM guides WHERE certification_level = 'master' AND is_active" -c "UPDATE guides SET is_active = false WHERE guide_id = 2" -c "COMMIT"
\echo '--- A removes Bakyt and commits: no error'
UPDATE guides SET is_active = false WHERE guide_id = 1;
COMMIT;
\echo '--- the rule is broken'
SELECT COUNT(*) AS active_masters FROM guides WHERE certification_level = 'master' AND is_active;
UPDATE guides SET is_active = true WHERE guide_id IN (1, 2);

\echo '===== PART 5: SERIALIZABLE stops it ====='
BEGIN ISOLATION LEVEL SERIALIZABLE;
\echo '--- the same steps: A counts 2'
SELECT COUNT(*) AS active_masters FROM guides WHERE certification_level = 'master' AND is_active;
\echo '--- B counts 2, removes Gulnara and commits'
\! psql -w -X -h localhost -U postgres -d trekbase -c "BEGIN ISOLATION LEVEL SERIALIZABLE" -c "SELECT COUNT(*) AS active_masters FROM guides WHERE certification_level = 'master' AND is_active" -c "UPDATE guides SET is_active = false WHERE guide_id = 2" -c "COMMIT"
\echo '--- A tries to remove Bakyt and is stopped, the app would now try again (EXPECTED ERROR)'
UPDATE guides SET is_active = false WHERE guide_id = 1;
COMMIT;
\echo '--- the rule still holds: one master is active'
SELECT COUNT(*) AS active_masters FROM guides WHERE certification_level = 'master' AND is_active;

\echo '===== CLEAN UP: original values ====='
UPDATE guides SET is_active = true WHERE guide_id IN (1, 2);
SELECT (SELECT price_per_person FROM treks WHERE trek_id = 40) AS price_trek_40,
       (SELECT COUNT(*) FROM guides WHERE certification_level = 'master' AND is_active) AS active_masters;
