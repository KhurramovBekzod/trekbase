# Two-window demo: a race for the last places

Trek 32 (Ala-Kul Loop, 3 July 2027) has 2 free places. Two customers each want both of them at the same moment. Only one may succeed.

## Preparation

Open two PowerShell windows, put them side by side and call them **A** and **B**. Run this in both:

```powershell
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -h localhost -U postgres -d trekbase
```

## Demo 1: checking without a lock

| Step | Window | Type this | What happens |
|---|---|---|---|
| 1 | A | `BEGIN;` | |
| 2 | B | `BEGIN;` | |
| 3 | A | `SELECT free_places FROM trek_details WHERE trek_id = 32;` | 2 |
| 4 | B | `SELECT free_places FROM trek_details WHERE trek_id = 32;` | 2, so B also thinks there is room |
| 5 | A | `INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status) VALUES (32, 1, 2, 360, 'confirmed');` | `INSERT 0 1` |
| 6 | B | `INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status) VALUES (32, 2, 2, 360, 'confirmed');` | **B hangs.** The trigger waits for A's lock on the trek |
| 7 | A | `COMMIT;` | A is done, and B gets an error at once: `Trek 32 has 0 free places, 2 requested` |
| 8 | B | `COMMIT;` | Answers `ROLLBACK`, because the transaction failed |

**Lesson:** the check in step 4 was out of date by step 6. Reading first and writing later is not safe without a lock. Here the trigger saved us.

Clean up in window A:

```sql
DELETE FROM bookings WHERE trek_id = 32 AND booking_id > 150;
```

## Demo 2: the right way, `SELECT ... FOR UPDATE`

This is how the web app books.

| Step | Window | Type this | What happens |
|---|---|---|---|
| 1 | A | `BEGIN;` | |
| 2 | B | `BEGIN;` | |
| 3 | A | `SELECT capacity FROM treks WHERE trek_id = 32 FOR UPDATE;` | A holds the lock |
| 4 | A | `SELECT free_places FROM trek_details WHERE trek_id = 32;` | 2 |
| 5 | B | `SELECT capacity FROM treks WHERE trek_id = 32 FOR UPDATE;` | **B hangs** before it can check anything |
| 6 | A | `INSERT INTO bookings (trek_id, customer_id, group_size, agreed_price, status) VALUES (32, 1, 2, 360, 'confirmed');` | `INSERT 0 1` |
| 7 | A | `COMMIT;` | A is done, and B continues |
| 8 | B | `SELECT free_places FROM trek_details WHERE trek_id = 32;` | 0, the correct answer |
| 9 | B | `ROLLBACK;` | B stops politely, without an error |

**Lesson:** lock first, then check. B waits, then sees the truth, so the app can say "Sorry, this trek is full".

Clean up in window A again:

```sql
DELETE FROM bookings WHERE trek_id = 32 AND booking_id > 150;
```

The clean-up assumes the original 150 bookings. If you have added your own bookings, use the IDs from the demo instead.

## Results on my machine

I ran both demos, and Demo 1 once more with `BEGIN ISOLATION LEVEL REPEATABLE READ;`.

| Demo | Isolation level | A | B | Places taken (capacity 10) |
|---|---|---|---|---|
| 1, no lock | READ COMMITTED (default) | booked | error from the trigger | 10 |
| 2, `FOR UPDATE` | READ COMMITTED (default) | booked | waited, then saw 0 | 10 |
| 1, no lock | REPEATABLE READ | booked | **also booked** | **12, overbooked** |

The last row is a known limit. At `REPEATABLE READ`, B keeps using its old snapshot, so even the trigger counts old data. The app uses the default level, where every statement sees the newest committed data.

## ACID in this demo

| Letter | Where you see it |
|---|---|
| Atomicity | Booking and payment are saved together or not at all (`02_rollback_and_savepoints.sql`) |
| Consistency | Constraints and triggers reject an overbooked trek |
| Isolation | B cannot see A's booking until A commits |
| Durability | After `COMMIT`, the booking survives a restart |
