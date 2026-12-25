# TrekBase: A Mountain Trek Booking and Management System

Final project for the Database course at AUCA (American University of Central Asia), by **Bekzod Khurramov**.

## Overview

TrekBase is a PostgreSQL database for a trekking company in Kyrgyzstan, with a small web app on top. The company runs guided treks of several days. It needs to know which treks have free places, who leads them, who booked and who paid.

The most important rule: **a trek can never be overbooked**, even when two people book the last places at the same moment.

All people, bookings and payments are invented.

## Features

**Database**
- 12 tables in 3NF, 4 views, 9 extra indexes and 3 triggers
- Seed data in CSV files: 15 routes, 40 treks, 60 customers, 150 bookings, 171 payments, 50 reviews
- 74 example queries, from `SELECT` to recursive queries and window functions
- Demonstrations of transactions, isolation levels, indexing and SQL injection
- CSV import and export, backup, and a restore that was really tested

**Web app**
- Search upcoming treks by name, region, difficulty and date
- Trek page with day-by-day huts, guide, free places and reviews
- Booking and cancelling, each in one transaction
- Admin pages with reports, treks, customers and bookings

## Tech stack

| Part | Technology |
|---|---|
| Database | PostgreSQL 18, plain SQL files run with `psql` |
| Web app | Python, FastAPI, psycopg 3 with plain SQL (no ORM), Jinja2 templates, one CSS file |

## Database design

The diagram shows the keys. The [full diagram](docs/er_diagram.md) has every column, the reason for each `ON DELETE` option, and the known limits.

```mermaid
erDiagram
    regions   ||--o{ routes          : "contains"
    routes    ||--o{ route_huts      : "is split into nights"
    huts      ||--o{ route_huts      : "hosts"
    routes    ||--o{ treks           : "is scheduled as"
    guides    ||--o{ treks           : "leads"
    guides    |o--o{ guides          : "mentors"
    guides    ||--o{ guide_languages : "speaks"
    languages ||--o{ guide_languages : "is spoken by"
    treks     ||--o{ bookings        : "receives"
    customers ||--o{ bookings        : "makes"
    bookings  ||--o{ payments        : "is paid by"
    bookings  ||--o| reviews         : "gets"

    regions {
        int  region_id PK
    }
    routes {
        int     route_id       PK
        int     region_id      FK
    }
    huts {
        int  hut_id     PK
    }
    route_huts {
        int route_id     PK, FK
        int night_number PK
        int hut_id       FK
    }
    guides {
        int     guide_id            PK
        int     mentor_id           FK
    }
    languages {
        int  language_id PK
    }
    guide_languages {
        int guide_id    PK, FK
        int language_id PK, FK
    }
    customers {
        int  customer_id   PK
    }
    treks {
        int     trek_id          PK
        int     route_id         FK
        int     guide_id         FK
    }
    bookings {
        int         booking_id   PK
        int         trek_id      FK
        int         customer_id  FK
    }
    payments {
        int         payment_id PK
        int         booking_id FK
    }
    reviews {
        int         booking_id PK, FK
    }
```

The same database in pgAdmin:

![ER diagram from pgAdmin](university_required/er_diagram_pgadmin.png)

How the business rules are enforced:

| Rule | Enforced by |
|---|---|
| No overbooking | A trigger that locks the trek and counts places, plus `SELECT ... FOR UPDATE` in the app |
| A guide cannot start two treks on one date | `UNIQUE (guide_id, start_date)` |
| Ratings 1 to 5, positive prices and group sizes | `CHECK` |
| One review per booking, only for completed bookings | Primary key on `reviews.booking_id`, plus a trigger |
| Cancelling frees places | Free places are calculated, never stored |

## Normalization summary

- **1NF:** every cell holds one value. Lists such as the languages of a guide have their own table.
- **2NF:** in the tables with a composite key (`route_huts`, `guide_languages`), nothing depends on only half of the key.
- **3NF:** no column depends on another non-key column. The end date of a trek is not stored, because it follows from the start date and the length of the route.

The full reasoning is in [docs/normalization.md](docs/normalization.md).

## SQL injection protection

Every query in the app uses parameters: the SQL text and the user input are sent to PostgreSQL separately, so input can never become a command. Sort columns come from a fixed whitelist.

I tried 23 attacks against the running app and none worked. See [security/sql_injection.md](security/sql_injection.md) for the attacks, the results and a list of every SQL statement in the app. [security/sql_injection_demo.sql](security/sql_injection_demo.sql) shows an unsafe query being attacked in `psql`.

## Project structure

```
trekbase/
├── setup_database.bat     one click: creates the whole database
├── database/              create database, schema, data, views, indexes
│   └── data/              seed data, one CSV file per table
├── queries/               basic, data operations, aggregates, joins, advanced
├── transactions/          booking, rollback, savepoints, isolation levels
├── indexing/              test data, EXPLAIN ANALYZE demo, measured results
├── security/              SQL injection demo and explanation
├── backup/                import, export, backup, restore test, disaster drill
├── app/                   the web app
│   ├── routers/           pages and their SQL
│   ├── templates/         HTML
│   └── static/            CSS, home page picture and route photos with credits
├── docs/                  ER diagram, normalization, lab topics map, screenshots
└── university_required/   pgAdmin diagram and Oracle certificate
```

## Setup on Windows

You need [PostgreSQL 18](https://www.postgresql.org/download/windows/), [Python 3.12 or newer](https://www.python.org/downloads/) and [Git](https://git-scm.com/download/win). The commands are for PowerShell.

**1. Get the project**

```powershell
git clone https://github.com/KhurramovBekzod/trekbase.git
cd trekbase
```

**2. Save your PostgreSQL password** (skip this if `psql` already connects without asking)

The project never contains a password. PostgreSQL reads it from a file in your user folder. Create the file:

```powershell
New-Item -ItemType Directory -Force "$env:APPDATA\postgresql" | Out-Null
notepad "$env:APPDATA\postgresql\pgpass.conf"
```

Write this line with your own password and save:

```
localhost:5432:*:postgres:YOUR_PASSWORD
```

**3. Create the database**

```powershell
.\setup_database.bat
```

It ends with `SETUP FINISHED`. **It deletes and recreates the `trekbase` database** every time, and touches no other database.

**4. Prepare the web app**

```powershell
python -m venv .venv
.\.venv\Scripts\python -m pip install -r requirements.txt
Copy-Item .env.example .env
```

## Running the SQL files

Put the PostgreSQL programs on the PATH of this window, then connect from the project folder:

```powershell
$env:PATH = "C:\Program Files\PostgreSQL\18\bin;$env:PATH"
psql -h localhost -U postgres -d trekbase
```

Useful commands inside `psql`:

| Command | What it does |
|---|---|
| `\dt` | List the tables |
| `\d bookings` | Show the columns, keys, constraints and triggers of one table |
| `\dv` and `\di` | List the views and the indexes |
| `\i queries/04_joins.sql` | Run a file |
| `\q` | Quit |

Or run a file directly:

```powershell
psql -h localhost -U postgres -d trekbase -f queries/01_basic_queries.sql
```

Statements that fail on purpose are marked `(EXPECTED ERROR)`.

## Running the web app

```powershell
.\.venv\Scripts\python -m uvicorn app.main:app --reload
```

Open <http://127.0.0.1:8000>. The admin pages are at <http://127.0.0.1:8000/admin>. Press `Ctrl+C` to stop.

There is **no login**, because this is a course demo: anyone who can open the app can use the admin pages and look up bookings by email. No real money moves, and refunds are not modelled.

## Queries overview

| File | Content |
|---|---|
| [01_basic_queries.sql](queries/01_basic_queries.sql) | WHERE, ORDER BY, LIMIT, LIKE, regex, IN, BETWEEN, NULL, CASE |
| [02_data_operations.sql](queries/02_data_operations.sql) | INSERT, UPDATE, DELETE, ON CONFLICT, bulk changes, CSV export |
| [03_aggregates.sql](queries/03_aggregates.sql) | GROUP BY, HAVING, STRING_AGG, ARRAY_AGG, FILTER, ROLLUP |
| [04_joins.sql](queries/04_joins.sql) | INNER, LEFT, RIGHT, FULL, CROSS and self joins |
| [05_advanced_queries.sql](queries/05_advanced_queries.sql) | Subqueries, EXISTS, CTEs, recursive CTE, window functions, set operations, pivot |

## Transactions

| File | Content |
|---|---|
| [01_booking_transaction.sql](transactions/01_booking_transaction.sql) | Booking and payment together, with `SELECT ... FOR UPDATE` |
| [02_rollback_and_savepoints.sql](transactions/02_rollback_and_savepoints.sql) | Undo everything, or only a part |
| [03_isolation_levels.sql](transactions/03_isolation_levels.sql) | READ COMMITTED, REPEATABLE READ and SERIALIZABLE |
| [isolation_demo.md](transactions/isolation_demo.md) | A race for the last places, step by step in two windows |

## Indexing results

Measured on 300,000 generated bookings, median of 11 runs:

| Query | Before | After |
|---|---|---|
| Bookings of one customer | 10.65 ms | 0.069 ms |
| 10 newest bookings | 18.42 ms | 0.051 ms |
| Pending bookings of one trek | 8.61 ms | 0.041 ms |
| Email in any letter case | 10.15 ms | 0.055 ms |
| All completed bookings (80% of the rows) | 18.86 ms | index not used |

Indexes make writing slower: inserting 50,000 rows took 305 ms with three indexes and 47 ms without. Details are in [indexing/results.md](indexing/results.md).

## Import and export

- [database/02_load_data.sql](database/02_load_data.sql) loads the seed data with `\copy`.
- [backup/import_csv.sql](backup/import_csv.sql) imports extra files. One has bad rows, which `ON_ERROR ignore` skips and the script lists.
- [backup/export_csv.sql](backup/export_csv.sql) writes 4 tables and 3 reports to [backup/exports/](backup/exports/).

## Backup and restore

```powershell
.\backup\backup.bat
.\backup\restore_test.bat
```

- `backup.bat` makes four files (custom format, plain SQL, schema only, data only) and keeps the newest 7 backups.
- `restore_test.bat` restores the newest backup into a separate database, `trekbase_restore_test`, and compares the row counts of all 12 tables.
- [disaster_drill.md](backup/disaster_drill.md): I deleted all 371 bookings, payments and reviews, restored them, and proved with fingerprints that the data was identical.
- [backup_strategy.md](backup/backup_strategy.md): how often, how long, a copy off the computer, and point-in-time recovery.

[backup/dumps/trekbase_full.sql](backup/dumps/trekbase_full.sql) is a complete dump of the finished database.

## Lab topics

| Lab | Topic | Where |
|---|---|---|
| 3, 10 | psql basics, viewing structure | [Running the SQL files](#running-the-sql-files) |
| 4, 12 | Querying | [queries/01](queries/01_basic_queries.sql) |
| 5 | Databases | [database/00](database/00_create_database.sql) |
| 6, 7, 8 | Data types, constraints, primary and foreign keys | [database/01](database/01_schema.sql) |
| 9 | Database design | [ER diagram](docs/er_diagram.md), [normalization](docs/normalization.md) |
| 11 | Data operations | [queries/02](queries/02_data_operations.sql) |
| 13 | Aggregates | [queries/03](queries/03_aggregates.sql) |
| 14 | Joins | [queries/04](queries/04_joins.sql) |
| 15 | Advanced querying | [queries/05](queries/05_advanced_queries.sql) |
| 16 | Transactions and ACID | [transactions/](transactions/) |
| 17 | Import, export, backup | [backup/](backup/) |

The [full map](docs/lab_topics_map.md) says what to look at in each file.

## Screenshots

Screenshots of the app and of `psql` are in [docs/screenshots/](docs/screenshots/).

## Author

**Bekzod Khurramov**, Software Engineering student, AUCA
