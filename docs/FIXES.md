# Fixes and what I learned

This project was built a while ago. I reopened it, ran it, and found problems.
This file records each fix: what was wrong, how I found it, what I changed, and
how I checked that it works. Each fix is its own commit.

## 1. The `login` table had no keys or rules

**Problem.** `login` had two columns, `email` and `password`, and nothing else.
The same email could be added many times with different passwords, so it was
unclear which row owned the account. Email and password could be empty, and the
table had no primary key.

**How I found it.** `\d login` in psql showed no primary key and no indexes. I
then inserted the same email twice and both rows were accepted.

**Fix.** [`database/migrations/001_login_and_cancellation.sql`](../database/migrations/001_login_and_cancellation.sql)
- `UNIQUE (email)`: an email can appear only once.
- `NOT NULL` on `email` and `password`.
- A `login_id SERIAL PRIMARY KEY` column. An email can change, an ID should not,
  and other tables can point to the ID.

**Check.** Inserting the same email twice now fails with
`duplicate key value violates unique constraint "login_email_key"`. Inserting a
row with a NULL email fails with a not-null violation. `\d login` shows
`login_pkey` and `login_email_key`.

## 2. A flight could be cancelled twice

**Problem.** Nothing stopped two rows in `cancelled_flights` for the same flight.

**Fix.** `UNIQUE (flight_id)` on `cancelled_flights`. In this schema each
`flight_id` is one specific flight with its own departure time (a flight on
another day has a different ID), so a flight can be cancelled at most once.

**Check.** Cancelling FL002 a second time fails with
`duplicate key value violates unique constraint "cancelled_flights_flight_id_key"`.
Cancelling a flight ID that does not exist fails on the existing foreign key.

## 3. The cancellation triggers were never attached

**Problem.** The schema had two trigger functions for cancellations
(`set_cancellation_datetime` and `update_flight_status_on_cancellation`), but the
only triggers in the schema were on `bookings`. Nothing called these functions.

**Fix.** Two triggers on `cancelled_flights`:
- `BEFORE INSERT` sets the cancellation time on the row before it is saved.
- `AFTER INSERT` marks the flight as `Cancelled` once the row is saved. It is
  `AFTER` because it changes a different table (`flights`).

**Check.** Inserting only a `flight_id` for FL002 created a row with the current
time in `cancellation_datetime`, and FL002's `flight_status` became `Cancelled`.
The flight stays in `flights`, because the airline still needs it for refunds,
rebooking and history.

## Things I learned along the way

- Rules belong in the database as well as in the code. The database refuses bad
  data even when the application has a bug.
- A sequence (`SERIAL`) never rolls back, so a failed insert still uses a
  number. Gaps in IDs are normal, so IDs must be unique, not gapless.
- Postgres lowercases unquoted names. `SkyLine` and `skyline` are different
  database names only if quoted.

## Known limitation

IDs such as `FL001` are `char(5)` text supplied by the client, so the 1000th
flight (`FL1000`) would not fit. A better design is a generated numeric key,
with the readable code built from it.
