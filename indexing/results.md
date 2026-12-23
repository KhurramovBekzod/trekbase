# Indexing results

Measured on my own computer: PostgreSQL 18.6 on Windows 11, 300,000 bookings and 50,000 customers of generated data.

Each number is the **median of 11 runs** of `02_indexing_demo.sql`, taken from the `Execution Time` line of `EXPLAIN ANALYZE`. One extra run came first as a warm-up and is not counted, so the data was already in memory. Parallel workers were switched off.

## Reading: before and after

| Query | Index | Before | After | Faster |
|---|---|---|---|---|
| Bookings of one customer | `(customer_id)` | 10.65 ms | 0.069 ms | about 150 times |
| 10 newest bookings | `(booked_at)` | 18.42 ms | 0.051 ms | about 360 times |
| Pending bookings of one trek | partial: `(trek_id) WHERE status = 'pending'` | 8.61 ms | 0.041 ms | about 210 times |
| Email in any letter case | expression: `(lower(email))` | 10.15 ms | 0.055 ms | about 185 times |
| All completed bookings (80% of the rows) | `(status)` | 18.86 ms | not used | no change |

**Before**, the plan shows `Seq Scan`: PostgreSQL reads every row and throws nearly all of them away. **After**, it shows `Index Scan` or `Bitmap Index Scan` and goes straight to the few rows it needs.

The last query shows that an index is not always useful. When most of the table matches, reading all of it once is cheaper, so PostgreSQL ignores the index.

## Writing: what indexes cost

| | Without indexes | With 3 indexes |
|---|---|---|
| Insert 50,000 rows | 47 ms | 305 ms (about 6.5 times slower) |

Insert times varied more between runs (32 to 85 ms without, 240 to 734 ms with), but the slowest run without indexes was still much faster than the fastest run with them.

| Object | Size |
|---|---|
| Table `bookings` | 20 MB |
| Index on `booked_at` | 6600 kB |
| Index on `customer_id` | 3312 kB |
| Partial index on pending bookings | 80 kB |

The partial index is tiny because it holds only 1% of the rows.

## What this means for TrekBase

- `database/04_indexes.sql` indexes the foreign keys and `treks.start_date`, because the app joins and searches on them.
- There is no index on `bookings.status`: it has only 4 values and most rows share one of them.
- With only 150 bookings, PostgreSQL often chooses a `Seq Scan` on the real tables anyway. The indexes matter when the company grows.

## Why the test data is separate

It lives in its own schema, `indexing_demo`, and is deleted after the demo. The app, the reports and the backups never see it, and the triggers on the real tables do not slow down the loading.

## Repeat it

```powershell
$env:PATH = "C:\Program Files\PostgreSQL\18\bin;$env:PATH"
psql -h localhost -U postgres -d trekbase -f indexing/01_generate_test_data.sql
psql -h localhost -U postgres -d trekbase -f indexing/02_indexing_demo.sql
psql -h localhost -U postgres -d trekbase -f indexing/03_remove_test_data.sql
```

Your timings will be a little different every time. The difference between before and after should stay large.
