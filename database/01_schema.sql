\set ON_ERROR_STOP on
SET client_min_messages = warning;

\echo '===== SCHEMA, PART 1: remove old tables so the script can be re-run ====='
DROP TABLE IF EXISTS reviews, payments, bookings, treks, customers, guide_languages,
    languages, guides, route_huts, huts, routes, regions CASCADE;

\echo '===== SCHEMA, PART 2: routes and huts ====='
CREATE TABLE regions (
    region_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name      TEXT NOT NULL UNIQUE
);

CREATE TABLE routes (
    route_id       INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_id      INTEGER NOT NULL REFERENCES regions ON DELETE RESTRICT,
    name           TEXT NOT NULL UNIQUE,
    difficulty     TEXT NOT NULL CHECK (difficulty IN ('easy', 'moderate', 'hard', 'expert')),
    duration_days  INTEGER NOT NULL CHECK (duration_days >= 1),
    distance_km    NUMERIC(5,1) NOT NULL CHECK (distance_km > 0),
    max_altitude_m INTEGER NOT NULL CHECK (max_altitude_m > 0),
    description    TEXT
);

CREATE TABLE huts (
    hut_id     INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       TEXT NOT NULL UNIQUE,
    altitude_m INTEGER NOT NULL CHECK (altitude_m > 0),
    beds       INTEGER NOT NULL CHECK (beds > 0)
);

-- M:N between routes and huts, with a composite primary key
CREATE TABLE route_huts (
    route_id     INTEGER NOT NULL REFERENCES routes ON DELETE CASCADE,
    night_number INTEGER NOT NULL CHECK (night_number >= 1),
    hut_id       INTEGER NOT NULL REFERENCES huts ON DELETE RESTRICT,
    PRIMARY KEY (route_id, night_number)
);

\echo '===== SCHEMA, PART 3: guides and languages ====='
-- mentor_id points back to the same table
CREATE TABLE guides (
    guide_id            INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name           TEXT NOT NULL,
    phone               TEXT NOT NULL UNIQUE,
    email               TEXT NOT NULL UNIQUE CHECK (email = lower(email) AND email LIKE '%_@_%'),
    certification_level TEXT NOT NULL
        CHECK (certification_level IN ('assistant', 'guide', 'senior', 'master')),
    hire_date           DATE NOT NULL,
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    mentor_id           INTEGER REFERENCES guides ON DELETE SET NULL,
    CHECK (mentor_id <> guide_id)
);

CREATE TABLE languages (
    language_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE
);

-- M:N between guides and languages
CREATE TABLE guide_languages (
    guide_id    INTEGER NOT NULL REFERENCES guides ON DELETE CASCADE,
    language_id INTEGER NOT NULL REFERENCES languages ON DELETE RESTRICT,
    PRIMARY KEY (guide_id, language_id)
);

\echo '===== SCHEMA, PART 4: customers, treks, bookings, payments, reviews ====='
CREATE TABLE customers (
    customer_id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name     TEXT NOT NULL,
    email         TEXT NOT NULL UNIQUE CHECK (email = lower(email) AND email LIKE '%_@_%'),
    phone         TEXT NOT NULL,
    country       TEXT,
    date_of_birth DATE
);

CREATE TABLE treks (
    trek_id          INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    route_id         INTEGER NOT NULL REFERENCES routes ON DELETE RESTRICT,
    guide_id         INTEGER NOT NULL REFERENCES guides ON DELETE RESTRICT,
    start_date       DATE NOT NULL,
    price_per_person NUMERIC(10,2) NOT NULL CHECK (price_per_person > 0),
    capacity         INTEGER NOT NULL CHECK (capacity > 0),
    CONSTRAINT treks_one_start_per_guide UNIQUE (guide_id, start_date)
);

CREATE TABLE bookings (
    booking_id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    trek_id      INTEGER NOT NULL REFERENCES treks ON DELETE RESTRICT,
    customer_id  INTEGER NOT NULL REFERENCES customers ON DELETE RESTRICT,
    group_size   INTEGER NOT NULL CHECK (group_size > 0),
    agreed_price NUMERIC(10,2) NOT NULL CHECK (agreed_price > 0),
    status       TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'confirmed', 'cancelled', 'completed')),
    booked_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE payments (
    payment_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id INTEGER NOT NULL REFERENCES bookings ON DELETE RESTRICT,
    amount     NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    method     TEXT NOT NULL CHECK (method IN ('cash', 'card', 'transfer')),
    paid_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 1:1 with bookings, because the primary key is also the foreign key
CREATE TABLE reviews (
    booking_id INTEGER PRIMARY KEY REFERENCES bookings ON DELETE CASCADE,
    rating     INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment    TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

\echo '===== SCHEMA, PART 5: triggers for rules a CHECK cannot express ====='
-- SET search_path lets the triggers find the tables during a restore too
-- Rule 1: a trek is never overbooked
CREATE OR REPLACE FUNCTION check_trek_capacity() RETURNS trigger LANGUAGE plpgsql
SET search_path = public AS $$
DECLARE
    places INTEGER;
    taken  INTEGER;
BEGIN
    IF NEW.status = 'cancelled' THEN
        RETURN NEW;
    END IF;

    -- Lock the trek so two bookings cannot count at the same time
    SELECT capacity INTO places FROM treks WHERE trek_id = NEW.trek_id FOR UPDATE;

    SELECT COALESCE(SUM(group_size), 0) INTO taken
    FROM bookings
    WHERE trek_id = NEW.trek_id AND status <> 'cancelled' AND booking_id <> NEW.booking_id;

    IF taken + NEW.group_size > places THEN
        RAISE EXCEPTION 'Trek % has % free places, % requested',
            NEW.trek_id, places - taken, NEW.group_size USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER bookings_check_capacity
BEFORE INSERT OR UPDATE OF trek_id, group_size, status ON bookings
FOR EACH ROW EXECUTE FUNCTION check_trek_capacity();

-- Rule 2: capacity cannot go below the places already taken
CREATE OR REPLACE FUNCTION check_capacity_change() RETURNS trigger LANGUAGE plpgsql
SET search_path = public AS $$
DECLARE
    taken INTEGER;
BEGIN
    SELECT COALESCE(SUM(group_size), 0) INTO taken
    FROM bookings
    WHERE trek_id = NEW.trek_id AND status <> 'cancelled';

    IF NEW.capacity < taken THEN
        RAISE EXCEPTION 'Trek % already has % places taken, capacity cannot be %',
            NEW.trek_id, taken, NEW.capacity USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER treks_check_capacity
BEFORE UPDATE OF capacity ON treks
FOR EACH ROW EXECUTE FUNCTION check_capacity_change();

-- Rule 3: only completed bookings can be reviewed
CREATE OR REPLACE FUNCTION check_review_booking() RETURNS trigger LANGUAGE plpgsql
SET search_path = public AS $$
DECLARE
    booking_status TEXT;
BEGIN
    SELECT status INTO booking_status FROM bookings WHERE booking_id = NEW.booking_id;

    IF booking_status <> 'completed' THEN
        RAISE EXCEPTION 'Booking % is %, only completed bookings can be reviewed',
            NEW.booking_id, booking_status USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER reviews_check_booking
BEFORE INSERT OR UPDATE OF booking_id ON reviews
FOR EACH ROW EXECUTE FUNCTION check_review_booking();

\echo '--- tables created'
\dt
