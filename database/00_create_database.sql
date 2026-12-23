\set ON_ERROR_STOP on
\echo '===== CREATE DATABASE: drop and recreate ONLY trekbase ====='
\c postgres
SET client_min_messages = warning;
DROP DATABASE IF EXISTS trekbase WITH (FORCE);
CREATE DATABASE trekbase ENCODING 'UTF8' TEMPLATE template0;
\c trekbase
