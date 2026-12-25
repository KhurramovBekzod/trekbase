# SQL injection

## The attack

SQL injection happens when a program builds a query by gluing user input into the SQL text. The database cannot see which part came from the programmer and which from the user, so input can become a command.

**This code is a bad example. It is not in the app.**

```python
# UNSAFE, never do this
email = "' OR '1'='1"
conn.execute(f"SELECT * FROM customers WHERE email = '{email}'")
```

PostgreSQL receives this, which is true for every row:

```sql
SELECT * FROM customers WHERE email = '' OR '1'='1'
```

I ran this snippet once outside the app: it returned **every customer**. The safe version below returned **0 rows** for the same input.

`sql_injection_demo.sql` shows three attacks in `psql`: reading other rows, stealing data from another table with `UNION`, and changing data with a second command. It runs in a transaction that is rolled back.

## The protection

**1. Parameters (the real protection).** The SQL text and the values travel to PostgreSQL separately. The value can never become SQL.

```python
# SAFE, this is how the app does it
conn.execute("SELECT customer_id FROM customers WHERE email = %s", (email,))
```

The `%s` is not Python text formatting. The values are a separate argument, and psycopg sends them on their own.

**2. A whitelist for column names.** A column name cannot be a parameter. For the sort order the user sends a word such as `price`, and the app looks up the real column in a fixed list (`SORT_COLUMNS` in `app/routers/public.py`). Anything else is refused. `sql.Identifier` then quotes the name.

**3. Input checks.** `app/validation.py` checks numbers, dates, emails, phones and lengths first. This gives friendly messages and stops many attacks early, but it is only an extra layer.

**4. No details in error messages.** Users never see database errors, which would help an attacker.

## Attacks on the running app

I tried these on 24 December 2026. Before and after each one, I compared a fingerprint of all 12 tables.

| Where | Input | Result | Data |
|---|---|---|---|
| Search box | `' OR '1'='1` | 0 treks found | unchanged |
| Search box | `%' OR 1=1 --` | 0 treks found | unchanged |
| Search box | `' UNION SELECT 1,email FROM customers --` | 0 treks found | unchanged |
| Search box | `'; DROP TABLE reviews; --` | 0 treks found | unchanged |
| Search box | `'; SELECT pg_sleep(5); --` | 0 treks found, no delay | unchanged |
| Sort order (URL) | `price_per_person; DROP TABLE reviews` | Refused by the whitelist | unchanged |
| Region (URL) | `1 OR 1=1` | Refused, not a number | unchanged |
| Trek number (URL) | `32 OR 1=1` | Page not found | unchanged |
| Email lookup | `' OR '1'='1` | Refused, not an email | unchanged |
| Email lookup | `'or'1'='1'--@x.com` | Passes the email check, 0 bookings found | unchanged |
| Email lookup | `'union/**/select/**/1--@x.com` | Passes the email check, 0 bookings found | unchanged |
| Email lookup | `';delete/**/from/**/payments;--@x.com` | Passes the email check, 0 bookings found | unchanged |
| Cancel, booking number | `151 OR 1=1` | Refused, not a number | unchanged |
| Cancel, email | `'or'1'='1'--@x.com` | No such booking | unchanged |
| Booking form, group size | `1; DROP TABLE bookings` | Refused, not a number | unchanged |
| Booking form, phone | `1'); DROP TABLE payments; --` | Refused | unchanged |
| Booking form, payment method | `card'); DELETE FROM payments; --` | Refused, not in the list | unchanged |
| Booking form, email | `' OR '1'='1` | Refused, not an email | unchanged |
| Booking form, name | `Web'); DROP TABLE reviews; --` | Booking made, **the text is saved as a strange name** | only the new booking |
| Admin, price | `1); DROP TABLE treks; --` | Refused, not a number | unchanged |
| Admin, status (URL) | `x' OR '1'='1` | Refused, not in the list | unchanged |
| Admin, customer search | `' OR '1'='1` | No customer found | unchanged |
| Admin, customer search | `x'); DROP TABLE customers; --` | No customer found | unchanged |

The name and the three `@x.com` emails are the most interesting tests. They passed the input checks and reached the database, and the parameters alone made them harmless.

## Every SQL statement in the app

Each statement is a fixed constant at the top of its file. I checked every `execute()` call: none builds SQL from user input.

| File | Statement | Parameters |
|---|---|---|
| `public.py` | `REGIONS` | none, no user input |
| `public.py` | `SEARCH_TREKS` | region, difficulty, date_from, date_to, name; sort column from the whitelist |
| `public.py` | `TREK` | trek id |
| `public.py` | `ITINERARY` | route id |
| `public.py` | `GUIDE` | guide id |
| `public.py` | `ROUTE_REVIEWS` | route id |
| `bookings.py` | `TREK_TO_BOOK` | trek id |
| `bookings.py` | `LOCK_TREK` | trek id |
| `bookings.py` | `FREE_PLACES` | trek id |
| `bookings.py` | `CREATE_CUSTOMER` | name, email, phone |
| `bookings.py` | `FIND_CUSTOMER` | email |
| `bookings.py` | `CREATE_BOOKING` | trek id, customer id, group size, price |
| `bookings.py` | `CREATE_PAYMENT` | booking id, amount, method |
| `bookings.py` | `BOOKINGS_BY_EMAIL` | email |
| `bookings.py` | `LOCK_BOOKING` | booking id, email |
| `bookings.py` | `CANCEL_BOOKING` | booking id |
| `admin.py` | `OCCUPANCY`, `MONTHLY_REVENUE`, `MONTHLY_STATISTICS`, `GUIDE_RANKING`, `POPULAR_ROUTES`, `UNPAID` | none, no user input |
| `admin.py` | `ALL_TREKS`, `ROUTES`, `ACTIVE_GUIDES` | none, no user input |
| `admin.py` | `CUSTOMERS` | search text, phone |
| `admin.py` | `CREATE_TREK` | start date, price, capacity, route id, guide id |
| `admin.py` | `BOOKINGS` | status |

## What this does not protect against

The app has no login, because it is a course demo. Anyone who can open it can use the admin pages, and anyone who knows an email can see its bookings. The app also connects as `postgres`, the most powerful user. A real system needs logins and a separate database user with only the rights it needs.
