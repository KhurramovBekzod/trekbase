# Lab topics map

Where each course topic is shown in the project.

| Lab | Topic | File | What to look at |
|---|---|---|---|
| 3 | psql basics | [README](../README.md#running-the-sql-files) | Connecting, `\i`, `\dt`, `\d` |
| 4 | First queries | [queries/01](../queries/01_basic_queries.sql) | Parts 1 to 3 |
| 5 | Databases | [database/00](../database/00_create_database.sql) | `DROP DATABASE`, `CREATE DATABASE`, `\c` |
| 6 | Data types and constraints | [database/01](../database/01_schema.sql) | INTEGER, NUMERIC, TEXT, DATE, TIMESTAMPTZ, BOOLEAN; NOT NULL, UNIQUE, CHECK, DEFAULT |
| 7 | Primary keys | [database/01](../database/01_schema.sql) | IDENTITY columns; composite keys in `route_huts` and `guide_languages` |
| 8 | Foreign keys and relationships | [database/01](../database/01_schema.sql), [er_diagram](er_diagram.md#relationships) | 1:1 `reviews`, 1:N, M:N, and why each ON DELETE option was chosen |
| 9 | Database design | [er_diagram](er_diagram.md), [normalization](normalization.md) | ER diagram, 1NF to 3NF |
| 10 | Viewing structure | [README](../README.md#running-the-sql-files), [pgAdmin diagram](../university_required/) | `\dt`, `\d table`, ERD For Database |
| 11 | Data operations | [queries/02](../queries/02_data_operations.sql), [database/02](../database/02_load_data.sql) | INSERT, UPDATE, DELETE, ON CONFLICT, bulk changes, `\copy` |
| 12 | Querying | [queries/01](../queries/01_basic_queries.sql) | LIKE, ILIKE, regex, IN, BETWEEN, NULL, CASE |
| 13 | Aggregates | [queries/03](../queries/03_aggregates.sql) | GROUP BY, HAVING, STRING_AGG, ARRAY_AGG, FILTER, ROLLUP |
| 14 | Joins | [queries/04](../queries/04_joins.sql) | INNER, LEFT, RIGHT, FULL, CROSS, self join |
| 15 | Advanced querying | [queries/05](../queries/05_advanced_queries.sql) | Subqueries, EXISTS, CTEs, recursive mentor tree, RANK, LAG, LEAD, running total, UNION, INTERSECT, EXCEPT, pivot |
| 16 | Transactions and ACID | [transactions/](../transactions/), [bookings.py](../app/routers/bookings.py) | COMMIT, ROLLBACK, SAVEPOINT, isolation levels, `FOR UPDATE` |
| 17 | Import, export, backup | [backup/](../backup/), [database/02](../database/02_load_data.sql) | CSV import with bad rows, export, `pg_dump`, `pg_restore`, disaster drill |
| – | Views | [database/03](../database/03_views.sql) | Calculated values that are not stored |
| – | Triggers | [database/01](../database/01_schema.sql) | Part 5: no overbooking |
| – | Indexing | [indexing/](../indexing/), [database/04](../database/04_indexes.sql) | EXPLAIN ANALYZE before and after |
| – | SQL injection | [security/](../security/), [app/routers/](../app/routers/) | The attack, `PREPARE`, parameters |
