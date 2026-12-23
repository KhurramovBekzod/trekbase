\set ON_ERROR_STOP on
SET client_min_messages = warning;
\echo '===== CLEAN UP: remove the test data, the real tables are not touched ====='
DROP SCHEMA IF EXISTS indexing_demo CASCADE;
\echo '--- schemas left in the database'
\dn
