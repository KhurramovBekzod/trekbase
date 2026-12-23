# Disaster drill

**The story:** someone cleans up old data and forgets the `WHERE`. All bookings, payments and reviews are gone. We get them back from the latest backup.

Run every command in PowerShell from `C:\TrekBase`, in the same window.

## Step 0: preparation

```powershell
$env:PATH = "C:\Program Files\PostgreSQL\18\bin;$env:PATH"
```

## Step 1: look at the data before

```powershell
psql -h localhost -U postgres -d trekbase -f backup/drill_counts.sql
```

The fingerprint is a short code calculated from all the content of a table. If one letter changes, the fingerprint changes too.

## Step 2: make a backup

```powershell
.\backup\backup.bat
```

**Do not continue unless it says `BACKUP FINISHED`.**

## Step 3: the "accident"

```powershell
psql -h localhost -U postgres -d trekbase -c "DELETE FROM reviews" -c "DELETE FROM payments" -c "DELETE FROM bookings"
```

`psql` saves each command at once, so there is no `ROLLBACK` to help us. Run the Step 1 command again: all three tables show 0 rows.

## Step 4: restore the three tables

Find the newest backup:

```powershell
$backup = Get-ChildItem backup\dumps\trekbase_*_full.dump | Sort-Object Name | Select-Object -Last 1
```

Put the rows back:

```powershell
pg_restore -h localhost -U postgres -d trekbase --data-only --single-transaction -t bookings -t payments -t reviews $backup.FullName
```

- `--data-only`: the tables still exist, only the rows are missing.
- `-t`: only the damaged tables. Customers and treks keep any newer changes.
- `--single-transaction`: everything comes back, or nothing changes.

No output means success.

## Step 5: prove that the data is back

```powershell
psql -h localhost -U postgres -d trekbase -f backup/drill_counts.sql
```

## My result

I ran this drill on 24 December 2026:

| Table | Before | After the accident | After the restore | Fingerprint before and after |
|---|---|---|---|---|
| bookings | 150 | 0 | 150 | same |
| payments | 171 | 0 | 171 | same |
| reviews | 50 | 0 | 50 | same |

## If the whole database is lost

Create it again and restore everything:

```powershell
createdb -h localhost -U postgres -T template0 trekbase
```

```powershell
pg_restore -h localhost -U postgres --exit-on-error -d trekbase $backup.FullName
```

I tested this way too, in `trekbase_restore_test`, with the same fingerprints.

## What the drill taught me

The first test restore failed with `relation "treks" does not exist`. A restore runs with an empty search path, so the overbooking trigger could not find the table. Adding `SET search_path = public` to the three trigger functions fixed it. A backup is only useful if you have tested the restore.
