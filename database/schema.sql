--
-- PostgreSQL database dump
--

-- Dumped from database version 16.2
-- Dumped by pg_dump version 16.2

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: cabin; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.cabin AS ENUM (
    'First-class',
    'Business',
    'Economy'
);


ALTER TYPE public.cabin OWNER TO postgres;

--
-- Name: gender; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.gender AS ENUM (
    'Male',
    'Female',
    'Other'
);


ALTER TYPE public.gender OWNER TO postgres;

--
-- Name: check_aircraft_capacity(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.check_aircraft_capacity() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    aircraft_capacity INT;
    booked_seats INT;
BEGIN
    SELECT capacity INTO aircraft_capacity
    FROM aircrafts a
    JOIN flights f ON f.aircraft_id = a.aircraft_id
    WHERE f.flight_id = NEW.flight_id;

    SELECT COUNT(*) INTO booked_seats
    FROM bookings
    WHERE flight_id = NEW.flight_id;

    IF booked_seats >= aircraft_capacity THEN
        RAISE EXCEPTION 'Cannot book more passengers. Aircraft capacity of % exceeded.', aircraft_capacity;
    END IF;

    RETURN NEW;
END;
$$;


ALTER FUNCTION public.check_aircraft_capacity() OWNER TO postgres;

--
-- Name: set_cancellation_datetime(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.set_cancellation_datetime() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.cancellation_datetime := CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;


ALTER FUNCTION public.set_cancellation_datetime() OWNER TO postgres;

--
-- Name: update_flight_status(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.update_flight_status() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    UPDATE flights
    SET flight_status = 'Booked'
    WHERE flights.flight_id = NEW.flight_id;
    RETURN NEW;
END;
$$;


ALTER FUNCTION public.update_flight_status() OWNER TO postgres;

--
-- Name: update_flight_status_on_cancellation(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.update_flight_status_on_cancellation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    UPDATE flights
    SET flight_status = 'Cancelled'
    WHERE flight_id = NEW.flight_id;
    RETURN NEW;
END;
$$;


ALTER FUNCTION public.update_flight_status_on_cancellation() OWNER TO postgres;

--
-- Name: update_seat_availability(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.update_seat_availability() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.status = 'Cancelled' THEN
        DELETE FROM bookings
        WHERE booking_id = NEW.booking_id
        AND passenger_id = NEW.passenger_id;
    ELSIF OLD.status = 'Cancelled' AND NEW.status = 'Confirmed' THEN
        INSERT INTO bookings (booking_id, booking_datetime, seat_number, cabin_class, status, ticket_number, passenger_id, flight_id)
        VALUES (NEW.booking_id, NEW.booking_datetime, NEW.seat_number, NEW.cabin_class, 'Confirmed', NEW.ticket_number, NEW.passenger_id, NEW.flight_id);
    END IF;
    RETURN NEW;
END;
$$;


ALTER FUNCTION public.update_seat_availability() OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: aircrafts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.aircrafts (
    aircraft_id character(5) NOT NULL,
    name character varying(100),
    model character varying(100),
    capacity integer
);


ALTER TABLE public.aircrafts OWNER TO postgres;

--
-- Name: airlines; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.airlines (
    airline_id character(5) NOT NULL,
    airline_name character varying(100),
    country character varying(100),
    address character varying(255)
);


ALTER TABLE public.airlines OWNER TO postgres;

--
-- Name: bookings; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.bookings (
    booking_id character(5) NOT NULL,
    booking_datetime timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    seat_number character varying(5),
    cabin_class public.cabin,
    status character varying(10),
    ticket_number character(13),
    passenger_id character(5),
    flight_id character(5)
);


ALTER TABLE public.bookings OWNER TO postgres;

--
-- Name: feedback; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.feedback (
    feedback_id character(5) NOT NULL,
    rating integer,
    comments text,
    feedback_datetime timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    passenger_id character(5),
    booking_id character(5)
);


ALTER TABLE public.feedback OWNER TO postgres;

--
-- Name: flights; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.flights (
    flight_id character(5) NOT NULL,
    duration_minutes interval,
    distance_km numeric(10,2),
    departure_time timestamp without time zone,
    arrival_time timestamp without time zone,
    flight_status character varying(100),
    departure_airport_code character(5),
    arrival_airport_code character(5),
    aircraft_id character(5),
    airline_id character(5)
);


ALTER TABLE public.flights OWNER TO postgres;

--
-- Name: airline_feedback_summary; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.airline_feedback_summary AS
 SELECT al.airline_name,
    avg(f.rating) AS avg_rating,
    count(f.feedback_id) AS total_feedback
   FROM (((public.feedback f
     JOIN public.bookings b ON ((f.booking_id = b.booking_id)))
     JOIN public.flights fl ON ((b.flight_id = fl.flight_id)))
     JOIN public.airlines al ON ((fl.airline_id = al.airline_id)))
  GROUP BY al.airline_name;


ALTER VIEW public.airline_feedback_summary OWNER TO postgres;

--
-- Name: payments; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.payments (
    payment_id character(5) NOT NULL,
    amount numeric(10,2),
    payment_datetime timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    payment_method character varying(100),
    booking_id character(5)
);


ALTER TABLE public.payments OWNER TO postgres;

--
-- Name: airline_revenue_report; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.airline_revenue_report AS
 SELECT al.airline_name,
    count(DISTINCT b.booking_id) AS total_bookings,
    COALESCE(sum(py.amount), (0)::numeric) AS total_revenue
   FROM (((public.airlines al
     LEFT JOIN public.flights f ON ((al.airline_id = f.airline_id)))
     LEFT JOIN public.bookings b ON ((f.flight_id = b.flight_id)))
     LEFT JOIN public.payments py ON ((b.booking_id = py.booking_id)))
  GROUP BY al.airline_name;


ALTER VIEW public.airline_revenue_report OWNER TO postgres;

--
-- Name: airport_crew; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.airport_crew (
    airportcrew_id character(5) NOT NULL,
    first_name character varying(100),
    last_name character varying(100),
    gender public.gender,
    "position" character varying(100),
    address character varying(255),
    contact_phone character varying(20),
    contact_email character varying(100),
    airport_id character(5)
);


ALTER TABLE public.airport_crew OWNER TO postgres;

--
-- Name: airports; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.airports (
    airport_id character(5) NOT NULL,
    airport_name character varying(100),
    city character varying(100),
    country character varying(100),
    contact_phone character varying(20),
    contact_email character varying(100)
);


ALTER TABLE public.airports OWNER TO postgres;

--
-- Name: baggage; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.baggage (
    baggage_id character(5) NOT NULL,
    weight numeric(10,2),
    fees numeric(10,2),
    passenger_id character(5),
    flight_id character(5)
);


ALTER TABLE public.baggage OWNER TO postgres;

--
-- Name: booked_seats; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.booked_seats AS
 SELECT flight_id,
    count(seat_number) AS total_booked_seats
   FROM public.bookings
  GROUP BY flight_id;


ALTER VIEW public.booked_seats OWNER TO postgres;

--
-- Name: passengers; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.passengers (
    passenger_id character(5) NOT NULL,
    first_name character varying(50),
    last_name character varying(50),
    date_of_birth date,
    gender public.gender,
    nationality character varying(50),
    passport_number character varying(20),
    address text,
    phone_number character varying(20),
    email character varying(100)
);


ALTER TABLE public.passengers OWNER TO postgres;

--
-- Name: booking_details; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.booking_details AS
 SELECT b.booking_id,
    b.booking_datetime,
    b.seat_number,
    b.cabin_class,
    b.status,
    b.ticket_number,
    p.first_name,
    p.last_name,
    p.date_of_birth,
    p.gender,
    p.nationality,
    p.passport_number,
    f.departure_time,
    f.arrival_time,
    f.flight_status,
    py.amount AS payment_amount,
    py.payment_datetime,
    py.payment_method
   FROM (((public.bookings b
     JOIN public.passengers p ON ((b.passenger_id = p.passenger_id)))
     JOIN public.flights f ON ((b.flight_id = f.flight_id)))
     LEFT JOIN public.payments py ON ((b.booking_id = py.booking_id)));


ALTER VIEW public.booking_details OWNER TO postgres;

--
-- Name: cancelled_flights; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.cancelled_flights (
    cancellation_id integer NOT NULL,
    cancellation_datetime timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    flight_id character(5)
);


ALTER TABLE public.cancelled_flights OWNER TO postgres;

--
-- Name: cancelled_flights_cancellation_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.cancelled_flights_cancellation_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.cancelled_flights_cancellation_id_seq OWNER TO postgres;

--
-- Name: cancelled_flights_cancellation_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.cancelled_flights_cancellation_id_seq OWNED BY public.cancelled_flights.cancellation_id;


--
-- Name: delayed_flights; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.delayed_flights AS
 SELECT f.flight_id,
    f.duration_minutes,
    f.distance_km,
    f.departure_time,
    f.arrival_time,
    f.flight_status,
    d.airport_name AS departure_airport,
    d.city AS departure_city,
    d.country AS departure_country,
    a.airport_name AS arrival_airport,
    a.city AS arrival_city,
    a.country AS arrival_country,
    al.airline_name
   FROM (((public.flights f
     JOIN public.airports d ON ((f.departure_airport_code = d.airport_id)))
     JOIN public.airports a ON ((f.arrival_airport_code = a.airport_id)))
     JOIN public.airlines al ON ((f.airline_id = al.airline_id)))
  WHERE ((f.flight_status)::text = 'Delayed'::text);


ALTER VIEW public.delayed_flights OWNER TO postgres;

--
-- Name: flight_crew; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.flight_crew (
    flightcrew_id character(5) NOT NULL,
    first_name character varying(100),
    last_name character varying(100),
    gender public.gender,
    "position" character varying(100),
    address character varying(255),
    contact_phone character varying(20),
    contact_email character varying(100),
    flight_id character(5)
);


ALTER TABLE public.flight_crew OWNER TO postgres;

--
-- Name: flight_details; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.flight_details AS
 SELECT f.flight_id,
    f.duration_minutes,
    f.distance_km,
    f.departure_time,
    f.arrival_time,
    f.flight_status,
    d.airport_name AS departure_airport,
    d.city AS departure_city,
    d.country AS departure_country,
    a.airport_name AS arrival_airport,
    a.city AS arrival_city,
    a.country AS arrival_country,
    al.airline_name,
    al.country AS airline_country,
    ac.name AS aircraft_name,
    ac.model AS aircraft_model,
    ac.capacity AS aircraft_capacity
   FROM ((((public.flights f
     JOIN public.airports d ON ((f.departure_airport_code = d.airport_id)))
     JOIN public.airports a ON ((f.arrival_airport_code = a.airport_id)))
     JOIN public.airlines al ON ((f.airline_id = al.airline_id)))
     JOIN public.aircrafts ac ON ((f.aircraft_id = ac.aircraft_id)));


ALTER VIEW public.flight_details OWNER TO postgres;

--
-- Name: flight_revenue_report; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.flight_revenue_report AS
 SELECT b.flight_id,
    count(b.booking_id) AS total_bookings,
    sum(py.amount) AS total_revenue
   FROM (public.bookings b
     LEFT JOIN public.payments py ON ((b.booking_id = py.booking_id)))
  GROUP BY b.flight_id;


ALTER VIEW public.flight_revenue_report OWNER TO postgres;

--
-- Name: flight_seat_availability; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.flight_seat_availability AS
 SELECT f.flight_id,
    a.capacity AS total_capacity,
    COALESCE(bs.total_booked_seats, (0)::bigint) AS total_booked_seats,
    (a.capacity - COALESCE(bs.total_booked_seats, (0)::bigint)) AS total_seats_available
   FROM ((public.flights f
     JOIN public.aircrafts a ON ((f.aircraft_id = a.aircraft_id)))
     LEFT JOIN public.booked_seats bs ON ((f.flight_id = bs.flight_id)));


ALTER VIEW public.flight_seat_availability OWNER TO postgres;

--
-- Name: login; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.login (
    email character varying(255),
    password character varying(255)
);


ALTER TABLE public.login OWNER TO postgres;

--
-- Name: passenger_flight_info; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.passenger_flight_info AS
 SELECT p.passenger_id,
    concat(p.first_name, ' ', p.last_name) AS passenger_name,
    p.nationality,
    p.gender,
    date_part('year'::text, age((p.date_of_birth)::timestamp with time zone)) AS age,
    b.ticket_number,
    al.airline_name,
    f.flight_id AS flight_number,
    f.departure_time,
    f.arrival_time,
    f.flight_status,
    b.booking_id,
    b.seat_number,
    b.cabin_class,
    b.status
   FROM (((public.passengers p
     JOIN public.bookings b ON ((p.passenger_id = b.passenger_id)))
     JOIN public.flights f ON ((b.flight_id = f.flight_id)))
     JOIN public.airlines al ON ((f.airline_id = al.airline_id)));


ALTER VIEW public.passenger_flight_info OWNER TO postgres;

--
-- Name: popular_destinations; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.popular_destinations AS
 SELECT (((a.city)::text || ', '::text) || (a.country)::text) AS destination,
    count(b.booking_id) AS total_bookings
   FROM ((public.airports a
     JOIN public.flights f ON ((a.airport_id = f.arrival_airport_code)))
     JOIN public.bookings b ON ((f.flight_id = b.flight_id)))
  GROUP BY (((a.city)::text || ', '::text) || (a.country)::text)
  ORDER BY (count(b.booking_id)) DESC;


ALTER VIEW public.popular_destinations OWNER TO postgres;

--
-- Name: cancelled_flights cancellation_id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.cancelled_flights ALTER COLUMN cancellation_id SET DEFAULT nextval('public.cancelled_flights_cancellation_id_seq'::regclass);


--
-- Name: aircrafts aircrafts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.aircrafts
    ADD CONSTRAINT aircrafts_pkey PRIMARY KEY (aircraft_id);


--
-- Name: airlines airlines_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.airlines
    ADD CONSTRAINT airlines_pkey PRIMARY KEY (airline_id);


--
-- Name: airport_crew airport_crew_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.airport_crew
    ADD CONSTRAINT airport_crew_pkey PRIMARY KEY (airportcrew_id);


--
-- Name: airports airports_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.airports
    ADD CONSTRAINT airports_pkey PRIMARY KEY (airport_id);


--
-- Name: baggage baggage_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.baggage
    ADD CONSTRAINT baggage_pkey PRIMARY KEY (baggage_id);


--
-- Name: bookings bookings_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_pkey PRIMARY KEY (booking_id);


--
-- Name: bookings bookings_ticket_number_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_ticket_number_key UNIQUE (ticket_number);


--
-- Name: cancelled_flights cancelled_flights_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.cancelled_flights
    ADD CONSTRAINT cancelled_flights_pkey PRIMARY KEY (cancellation_id);


--
-- Name: feedback feedback_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.feedback
    ADD CONSTRAINT feedback_pkey PRIMARY KEY (feedback_id);


--
-- Name: flight_crew flight_crew_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flight_crew
    ADD CONSTRAINT flight_crew_pkey PRIMARY KEY (flightcrew_id);


--
-- Name: flights flights_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flights
    ADD CONSTRAINT flights_pkey PRIMARY KEY (flight_id);


--
-- Name: passengers passengeremail; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.passengers
    ADD CONSTRAINT passengeremail UNIQUE (email);


--
-- Name: passengers passengers_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.passengers
    ADD CONSTRAINT passengers_pkey PRIMARY KEY (passenger_id);


--
-- Name: payments payments_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (payment_id);


--
-- Name: bookings unique_booking_per_flight; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT unique_booking_per_flight UNIQUE (flight_id, seat_number);


--
-- Name: bookings unique_booking_per_passenger; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT unique_booking_per_passenger UNIQUE (passenger_id, flight_id);


--
-- Name: idx_airport_crew_airport_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_airport_crew_airport_id ON public.airport_crew USING btree (airport_id);


--
-- Name: idx_baggage_flight_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_baggage_flight_id ON public.baggage USING btree (flight_id);


--
-- Name: idx_baggage_passenger_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_baggage_passenger_id ON public.baggage USING btree (passenger_id);


--
-- Name: idx_bookings_flight_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_bookings_flight_id ON public.bookings USING btree (flight_id);


--
-- Name: idx_bookings_flight_seat; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_bookings_flight_seat ON public.bookings USING btree (flight_id, seat_number);


--
-- Name: idx_bookings_passenger_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_bookings_passenger_id ON public.bookings USING btree (passenger_id);


--
-- Name: idx_bookings_ticket_number; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_bookings_ticket_number ON public.bookings USING btree (ticket_number);


--
-- Name: idx_flight_crew_flight_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_flight_crew_flight_id ON public.flight_crew USING btree (flight_id);


--
-- Name: idx_flights_aircraft_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_flights_aircraft_id ON public.flights USING btree (aircraft_id);


--
-- Name: idx_flights_airline_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_flights_airline_id ON public.flights USING btree (airline_id);


--
-- Name: idx_flights_arrival_airport_code; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_flights_arrival_airport_code ON public.flights USING btree (arrival_airport_code);


--
-- Name: idx_flights_departure_airport_code; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_flights_departure_airport_code ON public.flights USING btree (departure_airport_code);


--
-- Name: idx_passengers_email; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_passengers_email ON public.passengers USING btree (email);


--
-- Name: idx_payments_booking_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_payments_booking_id ON public.payments USING btree (booking_id);


--
-- Name: bookings after_booking_insert; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER after_booking_insert AFTER INSERT ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.update_flight_status();


--
-- Name: bookings manage_seat_availability; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER manage_seat_availability AFTER UPDATE ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.update_seat_availability();


--
-- Name: bookings trg_check_aircraft_capacity; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_check_aircraft_capacity BEFORE INSERT ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.check_aircraft_capacity();


--
-- Name: airport_crew airport_crew_airport_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.airport_crew
    ADD CONSTRAINT airport_crew_airport_id_fkey FOREIGN KEY (airport_id) REFERENCES public.airports(airport_id);


--
-- Name: baggage baggage_flight_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.baggage
    ADD CONSTRAINT baggage_flight_id_fkey FOREIGN KEY (flight_id) REFERENCES public.flights(flight_id);


--
-- Name: baggage baggage_passenger_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.baggage
    ADD CONSTRAINT baggage_passenger_id_fkey FOREIGN KEY (passenger_id) REFERENCES public.passengers(passenger_id);


--
-- Name: bookings bookings_flight_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_flight_id_fkey FOREIGN KEY (flight_id) REFERENCES public.flights(flight_id);


--
-- Name: bookings bookings_passenger_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_passenger_id_fkey FOREIGN KEY (passenger_id) REFERENCES public.passengers(passenger_id);


--
-- Name: cancelled_flights cancelled_flights_flight_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.cancelled_flights
    ADD CONSTRAINT cancelled_flights_flight_id_fkey FOREIGN KEY (flight_id) REFERENCES public.flights(flight_id);


--
-- Name: feedback feedback_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.feedback
    ADD CONSTRAINT feedback_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.bookings(booking_id);


--
-- Name: feedback feedback_passenger_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.feedback
    ADD CONSTRAINT feedback_passenger_id_fkey FOREIGN KEY (passenger_id) REFERENCES public.passengers(passenger_id);


--
-- Name: flight_crew flight_crew_flight_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flight_crew
    ADD CONSTRAINT flight_crew_flight_id_fkey FOREIGN KEY (flight_id) REFERENCES public.flights(flight_id);


--
-- Name: flights flights_aircraft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flights
    ADD CONSTRAINT flights_aircraft_id_fkey FOREIGN KEY (aircraft_id) REFERENCES public.aircrafts(aircraft_id);


--
-- Name: flights flights_airline_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flights
    ADD CONSTRAINT flights_airline_id_fkey FOREIGN KEY (airline_id) REFERENCES public.airlines(airline_id);


--
-- Name: flights flights_arrival_airport_code_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flights
    ADD CONSTRAINT flights_arrival_airport_code_fkey FOREIGN KEY (arrival_airport_code) REFERENCES public.airports(airport_id);


--
-- Name: flights flights_departure_airport_code_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.flights
    ADD CONSTRAINT flights_departure_airport_code_fkey FOREIGN KEY (departure_airport_code) REFERENCES public.airports(airport_id);


--
-- Name: payments payments_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.bookings(booking_id);


--
-- PostgreSQL database dump complete
--

