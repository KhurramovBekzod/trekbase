# Backup strategy

## What is backed up

`backup.bat` makes four files with the same timestamp in `backup/dumps/`:

| File | Content | Used for |
|---|---|---|
| `..._full.dump` | Everything, compressed custom format (`-Fc`) | Normal restores, also of single tables |
| `..._plain.sql` | Everything as readable SQL | Reading it, or restoring with only `psql` |
| `..._schema.sql` | Tables, constraints, triggers, views, indexes | An empty copy of the database |
| `..._data.sql` | Rows only | Loading data into an existing empty schema |

`pg_dump` works from one consistent snapshot, so people can keep using the app during a backup.

Users and passwords belong to the whole server and are not in these files. A company with several database users would also run `pg_dumpall --globals-only`.

## How often

| When | How |
|---|---|
| Every day | `backup.bat /quiet`, started by Windows Task Scheduler (for example at 02:00) |
| Before every schema change | `backup.bat` by hand |
| Once a month | `restore_test.bat`, because an untested backup is only a hope |

The daily schedule is a plan. It is not switched on for this course project.

## How long we keep them

`backup.bat` keeps the newest 7 backups, which is one week of daily backups. Old ones are deleted only after a new backup has succeeded. A real company would also keep one per month for a year.

## A copy off the computer

If the disk breaks or the laptop is stolen, backups on the same disk are lost too. The 3-2-1 rule: **3** copies, on **2** kinds of storage, with **1** in another place. For TrekBase, copy the newest `_full.dump` every day to a private cloud folder and every week to an external drive.

Real backups contain customer data, so the copies must be private and encrypted. The dump in this repository, `trekbase_full.sql`, contains only invented people.

## How to restore

| Problem | Solution |
|---|---|
| Some rows or one table are lost | `pg_restore --data-only -t <table>`, see [disaster_drill.md](disaster_drill.md) |
| The whole database is lost | `createdb`, then `pg_restore`, see [disaster_drill.md](disaster_drill.md) |
| Is a backup good? | `restore_test.bat` restores the newest one into `trekbase_restore_test` and compares row counts |
| Only the SQL file is there | Create an empty database, then `psql -d <database> -f backup/dumps/trekbase_full.sql` |

## How much can we lose?

- **RPO** (how much data we may lose): up to 24 hours with daily backups. A booking made after the last backup is gone.
- **RTO** (how long until we work again): the restore takes seconds for this small database. Noticing the problem takes longer.

## Point-in-time recovery (theory, not switched on here)

To lose minutes instead of a day, PostgreSQL can go back to any moment. It writes every change to the **WAL** (write-ahead log) before it changes the tables. If we keep the WAL files, we can replay them.

1. **Archive the WAL.** In `postgresql.conf`: `wal_level = replica`, `archive_mode = on`, and an `archive_command` that copies each finished WAL file to a safe place.
2. **Make a base backup** with `pg_basebackup`, a copy of the whole server's files.
3. **After a disaster**, restore the base backup, set `restore_command` and a target such as `recovery_target_time = '2027-07-01 14:59:00'`, and create an empty `recovery.signal` file.
4. **Start PostgreSQL.** It replays the WAL and stops just before the mistake.

| | `pg_dump` | Base backup + WAL |
|---|---|---|
| Restores to | The moment of the dump | Any moment |
| Covers | One database, or single tables | The whole server |
| Works with another major version | Yes | No |
| Effort | Small | Needs server settings and more storage |

For a small company, daily dumps are a good start. With online payments all day, WAL archiving is worth the effort.
