-- Migration 001: login keys, one cancellation per flight, cancellation triggers
--
-- BEFORE running this on a database that already holds data, run these two
-- queries. Both must return no rows. If they return rows, remove the duplicates
-- first, otherwise the UNIQUE rules below will be refused.
--
--   SELECT email, COUNT(*) FROM login GROUP BY email HAVING COUNT(*) > 1;
--   SELECT flight_id, COUNT(*) FROM cancelled_flights GROUP BY flight_id HAVING COUNT(*) > 1;
--
-- The whole file runs as one transaction: if any command fails, none of the
-- changes are kept.

BEGIN;

-- Fix 1: login table
-- Problem: The same email could be added more than once, each with a different
-- password, so it was unclear which row owned the account. Email and password
-- could also be empty, and the table had no primary key.
-- Fix: UNIQUE on email so it cannot repeat. NOT NULL on email and password so
-- neither can be empty. A login_id primary key column, so other tables can point
-- to a row by an ID that never changes (an email can change, an ID should not).

ALTER TABLE login ADD CONSTRAINT login_email_key UNIQUE (email);
ALTER TABLE login ALTER COLUMN email SET NOT NULL;
ALTER TABLE login ALTER COLUMN password SET NOT NULL;
ALTER TABLE login ADD COLUMN login_id SERIAL PRIMARY KEY;

-- Fix 2: one cancellation per flight
-- Problem: Nothing stopped the same flight from being cancelled twice, which
-- would create duplicate cancellation records.
-- Fix: UNIQUE on cancelled_flights.flight_id. Each flight_id is one specific
-- flight with its own departure time, so it can be cancelled at most once.

ALTER TABLE cancelled_flights
    ADD CONSTRAINT cancelled_flights_flight_id_key UNIQUE (flight_id);

-- Fix 3: connect the cancellation triggers
-- Problem: The trigger functions existed, but no trigger called them. Cancelling
-- a flight did not set the cancellation time or update the flight's status.
-- Fix: BEFORE INSERT sets the cancellation time on the row before it is saved.
-- AFTER INSERT marks the flight as 'Cancelled' once the cancellation row is saved.

CREATE TRIGGER trg_set_cancellation_datetime
BEFORE INSERT ON public.cancelled_flights
FOR EACH ROW EXECUTE FUNCTION public.set_cancellation_datetime();

CREATE TRIGGER trg_flight_cancelled
AFTER INSERT ON public.cancelled_flights
FOR EACH ROW EXECUTE FUNCTION public.update_flight_status_on_cancellation();

COMMIT;