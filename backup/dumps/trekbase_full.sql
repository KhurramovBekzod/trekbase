--
-- PostgreSQL database dump
--

\restrict PZEcOePiCrCghyi53gSvf7XeZRHuaM9gdcrsqImDiWYwwq2otOoxnxT1NyHknbP

-- Dumped from database version 18.6
-- Dumped by pg_dump version 18.6

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: check_capacity_change(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.check_capacity_change() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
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


ALTER FUNCTION public.check_capacity_change() OWNER TO postgres;

--
-- Name: check_review_booking(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.check_review_booking() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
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


ALTER FUNCTION public.check_review_booking() OWNER TO postgres;

--
-- Name: check_trek_capacity(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.check_trek_capacity() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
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


ALTER FUNCTION public.check_trek_capacity() OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: bookings; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.bookings (
    booking_id integer NOT NULL,
    trek_id integer NOT NULL,
    customer_id integer NOT NULL,
    group_size integer NOT NULL,
    agreed_price numeric(10,2) NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    booked_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT bookings_agreed_price_check CHECK ((agreed_price > (0)::numeric)),
    CONSTRAINT bookings_group_size_check CHECK ((group_size > 0)),
    CONSTRAINT bookings_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'confirmed'::text, 'cancelled'::text, 'completed'::text])))
);


ALTER TABLE public.bookings OWNER TO postgres;

--
-- Name: customers; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.customers (
    customer_id integer NOT NULL,
    full_name text NOT NULL,
    email text NOT NULL,
    phone text NOT NULL,
    country text,
    date_of_birth date,
    CONSTRAINT customers_email_check CHECK (((email = lower(email)) AND (email ~~ '%_@_%'::text)))
);


ALTER TABLE public.customers OWNER TO postgres;

--
-- Name: payments; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.payments (
    payment_id integer NOT NULL,
    booking_id integer NOT NULL,
    amount numeric(10,2) NOT NULL,
    method text NOT NULL,
    paid_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT payments_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT payments_method_check CHECK ((method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text])))
);


ALTER TABLE public.payments OWNER TO postgres;

--
-- Name: routes; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.routes (
    route_id integer NOT NULL,
    region_id integer NOT NULL,
    name text NOT NULL,
    difficulty text NOT NULL,
    duration_days integer NOT NULL,
    distance_km numeric(5,1) NOT NULL,
    max_altitude_m integer NOT NULL,
    description text,
    CONSTRAINT routes_difficulty_check CHECK ((difficulty = ANY (ARRAY['easy'::text, 'moderate'::text, 'hard'::text, 'expert'::text]))),
    CONSTRAINT routes_distance_km_check CHECK ((distance_km > (0)::numeric)),
    CONSTRAINT routes_duration_days_check CHECK ((duration_days >= 1)),
    CONSTRAINT routes_max_altitude_m_check CHECK ((max_altitude_m > 0))
);


ALTER TABLE public.routes OWNER TO postgres;

--
-- Name: treks; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.treks (
    trek_id integer NOT NULL,
    route_id integer NOT NULL,
    guide_id integer NOT NULL,
    start_date date NOT NULL,
    price_per_person numeric(10,2) NOT NULL,
    capacity integer NOT NULL,
    CONSTRAINT treks_capacity_check CHECK ((capacity > 0)),
    CONSTRAINT treks_price_per_person_check CHECK ((price_per_person > (0)::numeric))
);


ALTER TABLE public.treks OWNER TO postgres;

--
-- Name: booking_details; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.booking_details AS
 SELECT b.booking_id,
    b.status,
    b.group_size,
    b.agreed_price,
    b.booked_at,
    ((b.group_size)::numeric * b.agreed_price) AS total_price,
    COALESCE(p.paid, (0)::numeric) AS paid_amount,
        CASE
            WHEN (b.status = 'cancelled'::text) THEN (0)::numeric
            ELSE (((b.group_size)::numeric * b.agreed_price) - COALESCE(p.paid, (0)::numeric))
        END AS amount_due,
    c.customer_id,
    c.full_name AS customer_name,
    c.email,
    t.trek_id,
    t.start_date,
    r.name AS route_name
   FROM ((((public.bookings b
     JOIN public.customers c ON ((c.customer_id = b.customer_id)))
     JOIN public.treks t ON ((t.trek_id = b.trek_id)))
     JOIN public.routes r ON ((r.route_id = t.route_id)))
     LEFT JOIN ( SELECT payments.booking_id,
            sum(payments.amount) AS paid
           FROM public.payments
          GROUP BY payments.booking_id) p ON ((p.booking_id = b.booking_id)));


ALTER VIEW public.booking_details OWNER TO postgres;

--
-- Name: bookings_booking_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.bookings ALTER COLUMN booking_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bookings_booking_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: customers_customer_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.customers ALTER COLUMN customer_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.customers_customer_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: guide_languages; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.guide_languages (
    guide_id integer NOT NULL,
    language_id integer NOT NULL
);


ALTER TABLE public.guide_languages OWNER TO postgres;

--
-- Name: guide_ratings; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.guide_ratings AS
SELECT
    NULL::integer AS guide_id,
    NULL::text AS full_name,
    NULL::text AS certification_level,
    NULL::boolean AS is_active,
    NULL::bigint AS review_count,
    NULL::numeric AS average_rating;


ALTER VIEW public.guide_ratings OWNER TO postgres;

--
-- Name: guides; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.guides (
    guide_id integer NOT NULL,
    full_name text NOT NULL,
    phone text NOT NULL,
    email text NOT NULL,
    certification_level text NOT NULL,
    hire_date date NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    mentor_id integer,
    CONSTRAINT guides_certification_level_check CHECK ((certification_level = ANY (ARRAY['assistant'::text, 'guide'::text, 'senior'::text, 'master'::text]))),
    CONSTRAINT guides_check CHECK ((mentor_id <> guide_id)),
    CONSTRAINT guides_email_check CHECK (((email = lower(email)) AND (email ~~ '%_@_%'::text)))
);


ALTER TABLE public.guides OWNER TO postgres;

--
-- Name: guides_guide_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.guides ALTER COLUMN guide_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.guides_guide_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: huts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.huts (
    hut_id integer NOT NULL,
    name text NOT NULL,
    altitude_m integer NOT NULL,
    beds integer NOT NULL,
    CONSTRAINT huts_altitude_m_check CHECK ((altitude_m > 0)),
    CONSTRAINT huts_beds_check CHECK ((beds > 0))
);


ALTER TABLE public.huts OWNER TO postgres;

--
-- Name: huts_hut_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.huts ALTER COLUMN hut_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.huts_hut_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: languages; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.languages (
    language_id integer NOT NULL,
    name text NOT NULL
);


ALTER TABLE public.languages OWNER TO postgres;

--
-- Name: languages_language_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.languages ALTER COLUMN language_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.languages_language_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: payments_payment_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.payments ALTER COLUMN payment_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.payments_payment_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: regions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.regions (
    region_id integer NOT NULL,
    name text NOT NULL
);


ALTER TABLE public.regions OWNER TO postgres;

--
-- Name: regions_region_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.regions ALTER COLUMN region_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.regions_region_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: reviews; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.reviews (
    booking_id integer NOT NULL,
    rating integer NOT NULL,
    comment text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT reviews_rating_check CHECK (((rating >= 1) AND (rating <= 5)))
);


ALTER TABLE public.reviews OWNER TO postgres;

--
-- Name: route_huts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.route_huts (
    route_id integer NOT NULL,
    night_number integer NOT NULL,
    hut_id integer NOT NULL,
    CONSTRAINT route_huts_night_number_check CHECK ((night_number >= 1))
);


ALTER TABLE public.route_huts OWNER TO postgres;

--
-- Name: route_itinerary; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.route_itinerary AS
 SELECT rh.route_id,
    r.name AS route_name,
    rh.night_number,
    h.hut_id,
    h.name AS hut_name,
    h.altitude_m,
    h.beds
   FROM ((public.route_huts rh
     JOIN public.routes r ON ((r.route_id = rh.route_id)))
     JOIN public.huts h ON ((h.hut_id = rh.hut_id)));


ALTER VIEW public.route_itinerary OWNER TO postgres;

--
-- Name: routes_route_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.routes ALTER COLUMN route_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.routes_route_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: trek_details; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.trek_details AS
 SELECT t.trek_id,
    t.start_date,
    ((t.start_date + r.duration_days) - 1) AS end_date,
    t.price_per_person,
    t.capacity,
    COALESCE(b.taken, (0)::bigint) AS taken_places,
    (t.capacity - COALESCE(b.taken, (0)::bigint)) AS free_places,
    r.route_id,
    r.name AS route_name,
    r.difficulty,
    r.duration_days,
    rg.region_id,
    rg.name AS region_name,
    g.guide_id,
    g.full_name AS guide_name
   FROM ((((public.treks t
     JOIN public.routes r ON ((r.route_id = t.route_id)))
     JOIN public.regions rg ON ((rg.region_id = r.region_id)))
     JOIN public.guides g ON ((g.guide_id = t.guide_id)))
     LEFT JOIN ( SELECT bookings.trek_id,
            sum(bookings.group_size) AS taken
           FROM public.bookings
          WHERE (bookings.status <> 'cancelled'::text)
          GROUP BY bookings.trek_id) b ON ((b.trek_id = t.trek_id)));


ALTER VIEW public.trek_details OWNER TO postgres;

--
-- Name: treks_trek_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.treks ALTER COLUMN trek_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.treks_trek_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Data for Name: bookings; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.bookings (booking_id, trek_id, customer_id, group_size, agreed_price, status, booked_at) FROM stdin;
1	1	49	2	110.00	completed	2026-01-15 19:41:00+05
2	2	21	2	110.00	completed	2026-01-29 16:33:00+05
3	2	48	3	110.00	completed	2026-01-31 12:38:00+05
4	1	2	1	110.00	cancelled	2026-02-07 16:12:00+05
5	2	10	2	110.00	cancelled	2026-03-04 13:18:00+05
6	3	11	2	220.00	cancelled	2026-03-04 19:29:00+05
7	5	50	3	170.00	completed	2026-03-08 17:52:00+05
8	4	36	2	110.00	completed	2026-03-09 14:32:00+05
9	5	39	2	170.00	completed	2026-03-13 17:08:00+05
10	1	6	3	110.00	completed	2026-03-15 09:16:00+05
11	4	12	1	110.00	completed	2026-03-15 16:14:00+05
12	5	2	1	170.00	cancelled	2026-03-16 10:26:00+05
13	2	26	1	110.00	completed	2026-03-17 19:07:00+05
14	2	9	2	110.00	completed	2026-03-25 16:40:00+05
15	1	54	2	110.00	completed	2026-03-31 19:13:00+05
16	1	36	3	110.00	completed	2026-04-02 12:14:00+05
17	2	8	1	110.00	completed	2026-04-06 12:03:00+05
18	3	12	4	220.00	completed	2026-04-07 11:50:00+05
19	10	19	4	210.00	completed	2026-04-08 10:25:00+05
20	3	44	1	220.00	completed	2026-04-11 17:58:00+05
21	4	31	2	110.00	completed	2026-04-13 17:08:00+05
22	10	22	1	210.00	completed	2026-04-14 09:23:00+05
23	3	45	2	220.00	completed	2026-04-15 08:47:00+05
24	6	6	2	280.00	completed	2026-04-18 15:25:00+05
25	4	54	2	110.00	completed	2026-04-19 10:45:00+05
26	7	9	1	165.00	completed	2026-04-19 13:04:00+05
27	3	21	1	220.00	completed	2026-04-19 13:49:00+05
28	12	2	2	165.00	completed	2026-04-20 09:33:00+05
29	8	19	2	340.00	completed	2026-04-21 17:57:00+05
30	3	9	1	220.00	completed	2026-04-21 17:57:00+05
31	12	3	2	165.00	completed	2026-04-23 14:58:00+05
32	9	42	3	210.00	completed	2026-04-25 16:05:00+05
33	7	27	2	165.00	completed	2026-04-27 09:30:00+05
34	7	26	4	165.00	completed	2026-05-01 13:05:00+05
35	5	45	3	170.00	completed	2026-05-04 08:16:00+05
36	15	36	2	280.00	completed	2026-05-07 11:31:00+05
37	4	18	2	110.00	cancelled	2026-05-07 15:01:00+05
38	16	53	1	510.00	completed	2026-05-09 15:25:00+05
39	11	38	1	425.00	completed	2026-05-12 09:17:00+05
40	6	18	2	280.00	completed	2026-05-12 12:28:00+05
41	7	33	1	165.00	completed	2026-05-12 16:26:00+05
42	7	42	3	165.00	completed	2026-05-16 11:33:00+05
43	9	54	2	210.00	completed	2026-05-18 11:02:00+05
44	8	11	1	340.00	completed	2026-05-18 15:00:00+05
45	8	53	3	340.00	completed	2026-05-19 16:57:00+05
46	10	6	1	210.00	completed	2026-05-24 16:41:00+05
47	8	18	3	340.00	completed	2026-05-24 17:51:00+05
48	10	26	3	210.00	completed	2026-05-25 14:13:00+05
49	16	6	2	510.00	cancelled	2026-05-29 15:28:00+05
50	7	6	3	165.00	completed	2026-06-03 10:25:00+05
51	15	45	1	280.00	completed	2026-06-03 18:59:00+05
52	8	36	1	340.00	completed	2026-06-08 14:53:00+05
53	17	28	4	210.00	completed	2026-06-09 10:33:00+05
54	17	51	2	210.00	completed	2026-06-10 12:41:00+05
55	12	36	3	165.00	cancelled	2026-06-10 14:10:00+05
56	11	9	3	425.00	completed	2026-06-10 19:00:00+05
57	14	24	2	1170.00	cancelled	2026-06-11 13:05:00+05
58	9	11	4	210.00	completed	2026-06-12 14:54:00+05
59	20	24	1	210.00	completed	2026-06-13 08:38:00+05
60	10	21	2	210.00	completed	2026-06-13 13:00:00+05
61	20	36	2	210.00	completed	2026-06-16 09:53:00+05
62	14	12	3	1170.00	completed	2026-06-22 13:48:00+05
63	18	30	2	340.00	completed	2026-06-23 09:56:00+05
64	16	3	1	510.00	completed	2026-06-30 15:16:00+05
65	20	26	2	210.00	completed	2026-06-30 15:32:00+05
66	15	46	2	280.00	completed	2026-07-02 15:33:00+05
67	18	4	2	340.00	completed	2026-07-02 15:39:00+05
68	20	46	1	210.00	completed	2026-07-03 18:27:00+05
69	12	25	2	165.00	completed	2026-07-10 14:21:00+05
70	18	5	3	340.00	completed	2026-07-13 17:32:00+05
71	15	26	4	280.00	cancelled	2026-07-16 16:12:00+05
72	17	5	2	210.00	completed	2026-07-18 09:05:00+05
73	21	18	2	110.00	completed	2026-07-18 18:25:00+05
74	14	17	3	1170.00	completed	2026-07-20 18:18:00+05
75	20	49	2	210.00	completed	2026-07-22 11:31:00+05
76	21	16	1	110.00	cancelled	2026-07-24 13:12:00+05
77	21	49	1	110.00	completed	2026-07-30 11:47:00+05
78	19	18	1	165.00	completed	2026-08-01 09:37:00+05
79	22	9	1	110.00	completed	2026-08-07 17:31:00+05
80	18	3	1	340.00	completed	2026-08-11 16:28:00+05
81	22	17	2	110.00	completed	2026-08-13 15:49:00+05
82	17	11	2	210.00	completed	2026-08-16 10:11:00+05
83	20	54	2	210.00	completed	2026-08-18 12:46:00+05
84	22	40	2	110.00	completed	2026-08-26 18:25:00+05
85	21	6	3	110.00	completed	2026-08-27 14:25:00+05
86	22	36	1	110.00	completed	2026-09-16 09:38:00+05
87	22	39	2	110.00	completed	2026-09-16 15:56:00+05
88	34	27	1	225.00	confirmed	2026-09-23 15:11:00+05
89	21	47	4	110.00	completed	2026-09-25 10:02:00+05
90	22	37	1	110.00	completed	2026-09-26 10:45:00+05
91	30	30	1	180.00	confirmed	2026-09-30 09:41:00+05
92	34	44	3	225.00	confirmed	2026-09-30 14:19:00+05
93	22	27	3	110.00	completed	2026-10-02 12:15:00+05
94	28	1	2	120.00	pending	2026-10-02 17:45:00+05
95	36	24	1	435.00	cancelled	2026-10-03 14:02:00+05
96	25	16	2	120.00	cancelled	2026-10-05 08:16:00+05
97	29	18	1	300.00	confirmed	2026-10-05 12:57:00+05
98	23	7	2	120.00	confirmed	2026-10-11 10:34:00+05
99	27	12	3	240.00	cancelled	2026-10-12 18:02:00+05
100	31	23	1	165.00	confirmed	2026-10-13 10:40:00+05
101	32	39	2	360.00	confirmed	2026-10-17 08:13:00+05
102	34	21	2	225.00	confirmed	2026-10-19 15:11:00+05
103	36	9	1	435.00	pending	2026-10-21 12:51:00+05
104	38	54	1	540.00	confirmed	2026-10-22 11:37:00+05
105	38	47	2	540.00	confirmed	2026-10-23 10:36:00+05
106	31	11	3	165.00	confirmed	2026-10-23 14:06:00+05
107	34	15	1	225.00	confirmed	2026-10-27 11:11:00+05
108	25	6	2	120.00	confirmed	2026-10-27 16:32:00+05
109	27	18	3	240.00	confirmed	2026-10-28 09:03:00+05
110	26	9	1	120.00	confirmed	2026-11-02 09:36:00+05
111	23	12	2	120.00	confirmed	2026-11-04 10:40:00+05
112	26	24	3	120.00	confirmed	2026-11-06 15:49:00+05
113	26	18	2	120.00	confirmed	2026-11-06 17:05:00+05
114	27	9	4	240.00	confirmed	2026-11-07 09:09:00+05
115	30	32	2	180.00	cancelled	2026-11-07 14:26:00+05
116	34	10	3	225.00	cancelled	2026-11-08 12:10:00+05
117	23	15	2	120.00	confirmed	2026-11-08 17:23:00+05
118	24	46	3	180.00	confirmed	2026-11-10 15:10:00+05
119	31	1	2	165.00	confirmed	2026-11-14 19:49:00+05
120	38	44	3	540.00	pending	2026-11-15 12:17:00+05
121	33	24	1	210.00	confirmed	2026-11-16 18:19:00+05
122	26	21	1	120.00	pending	2026-11-19 09:49:00+05
123	32	19	2	360.00	confirmed	2026-11-19 15:53:00+05
124	30	51	1	180.00	confirmed	2026-11-20 11:47:00+05
125	31	44	2	180.00	pending	2026-11-20 14:52:00+05
126	27	49	2	240.00	confirmed	2026-11-22 19:34:00+05
127	31	27	1	180.00	cancelled	2026-11-23 15:58:00+05
128	39	40	2	360.00	pending	2026-11-24 09:53:00+05
129	28	21	1	120.00	confirmed	2026-11-27 10:25:00+05
130	33	22	1	225.00	confirmed	2026-11-27 12:08:00+05
131	27	51	1	240.00	confirmed	2026-11-28 13:04:00+05
132	36	51	2	450.00	confirmed	2026-11-28 13:23:00+05
133	29	9	1	300.00	confirmed	2026-11-28 17:52:00+05
134	34	29	1	225.00	confirmed	2026-11-30 15:38:00+05
135	35	36	4	1215.00	confirmed	2026-12-02 18:50:00+05
136	32	18	2	360.00	confirmed	2026-12-04 09:47:00+05
137	25	20	1	120.00	confirmed	2026-12-07 16:48:00+05
138	32	27	2	360.00	confirmed	2026-12-08 15:29:00+05
139	31	54	2	180.00	confirmed	2026-12-09 09:16:00+05
140	25	40	2	120.00	cancelled	2026-12-12 08:48:00+05
141	33	15	3	225.00	confirmed	2026-12-14 18:02:00+05
142	38	27	4	540.00	cancelled	2026-12-16 17:59:00+05
143	34	19	1	225.00	confirmed	2026-12-17 11:16:00+05
144	35	6	2	1215.00	confirmed	2026-12-18 15:35:00+05
145	33	44	2	225.00	cancelled	2026-12-19 09:39:00+05
146	23	21	2	120.00	confirmed	2026-12-19 09:55:00+05
147	34	53	2	225.00	cancelled	2026-12-19 11:06:00+05
148	24	12	2	180.00	confirmed	2026-12-21 13:26:00+05
149	29	24	2	300.00	pending	2026-12-22 14:57:00+05
150	36	17	2	450.00	pending	2026-12-22 19:48:00+05
\.


--
-- Data for Name: customers; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.customers (customer_id, full_name, email, phone, country, date_of_birth) FROM stdin;
1	Kanykei Ergeshova	kanykei.ergeshova@example.com	+996 700 699 001	Kyrgyzstan	2000-08-27
2	Megan Caldwell	megan.caldwell@example.com	+1 555 470 002	United States	1986-11-22
3	Jyldyz Ibraimova	jyldyz.ibraimova@example.com	+996 700 354 003	Kyrgyzstan	1976-02-16
4	Lea Fontaine	lea.fontaine@example.com	+33 555 815 004	France	1981-11-24
5	Sanne Dekker	sanne.dekker@example.com	+31 555 183 005	Netherlands	1986-12-08
6	Minjun Seo	minjun.seo@example.com	+82 555 637 006	South Korea	2004-06-01
7	Jasur Karimov	jasur.karimov@example.com	+998 555 996 007	Uzbekistan	1990-10-25
8	Nurbek Kerimov	nurbek.kerimov@example.com	+996 700 846 008	Kyrgyzstan	2000-04-07
9	Aida Asanova	aida.asanova@example.com	+996 700 394 009	Kyrgyzstan	1966-07-26
10	Saltanat Mambetova	saltanat.mambetova@example.com	+996 700 220 010	Kyrgyzstan	1997-07-06
11	Zarina Musaeva	zarina.musaeva@example.com	+996 700 268 011	Kyrgyzstan	\N
12	Kanat Sultanov	kanat.sultanov@example.com	+996 700 255 012	Kyrgyzstan	2003-11-13
13	Elnura Zhakypova	elnura.zhakypova@example.com	+996 700 531 013	Kyrgyzstan	1963-07-08
14	Dana Kairatova	dana.kairatova@example.com	+7 555 784 014	Kazakhstan	1966-12-18
15	Giulia Ferraro	giulia.ferraro@example.com	+39 555 882 015	Italy	1988-02-23
16	Marta Zielinska	marta.zielinska@example.com	+48 555 448 016	Poland	1991-06-01
17	Syrgak Niyazov	syrgak.niyazov@example.com	+996 700 708 017	\N	2004-07-23
18	Hugo Mercier	hugo.mercier@example.com	+33 555 693 018	France	2000-12-04
19	Tynchtyk Esenov	tynchtyk.esenov@example.com	+996 700 170 019	Kyrgyzstan	1968-05-24
20	Rachel Donovan	rachel.donovan@example.com	+1 555 376 020	United States	2002-07-14
21	Ruslan Toktosunov	ruslan.toktosunov@example.com	+996 700 813 021	Kyrgyzstan	1965-10-30
22	Nilufar Rashidova	nilufar.rashidova@example.com	+998 555 162 022	Uzbekistan	\N
23	Yerlan Suleimenov	yerlan.suleimenov@example.com	+7 555 762 023	Kazakhstan	1999-12-24
24	Emily Hargreaves	emily.hargreaves@example.com	+44 555 391 024	United Kingdom	1994-08-11
25	Tyler Brooks	tyler.brooks@example.com	+1 555 784 025	United States	1991-02-17
26	Reto Baumann	reto.baumann@example.com	+41 555 123 026	Switzerland	2001-06-02
27	Yui Okada	yui.okada@example.com	+81 555 463 027	Japan	1975-01-28
28	Daan Visser	daan.visser@example.com	+31 555 725 028	Netherlands	1970-07-03
29	Perizat Akmatova	perizat.akmatova@example.com	+996 700 605 029	Kyrgyzstan	1965-04-15
30	Almaz Beishenov	almaz.beishenov@example.com	+996 700 323 030	Kyrgyzstan	1985-10-14
31	Camille Laurent	camille.laurent@example.com	+33 555 232 031	France	1982-03-19
32	Lukas Brandt	lukas.brandt@example.com	+49 555 507 032	Germany	1995-01-27
33	Nina Zurcher	nina.zurcher@example.com	+41 555 992 033	Switzerland	\N
34	Marie Schuster	marie.schuster@example.com	+49 555 182 034	\N	1974-12-04
35	Mirlan Usenov	mirlan.usenov@example.com	+996 700 559 035	Kyrgyzstan	1996-01-13
36	Eldiyar Turgunov	eldiyar.turgunov@example.com	+996 700 662 036	Kyrgyzstan	1984-12-04
37	Ethan Marsh	ethan.marsh@example.com	+1 555 240 037	United States	1998-08-16
38	Thomas Ashdown	thomas.ashdown@example.com	+44 555 984 038	United Kingdom	1984-12-23
39	Felix Neumann	felix.neumann@example.com	+49 555 823 039	Germany	1997-04-04
40	Sean O'Brien	sean.obrien@example.com	+353 555 467 040	Ireland	1994-02-17
41	Nazgul Orozova	nazgul.orozova@example.com	+996 700 336 041	Kyrgyzstan	1973-07-16
42	Jiwoo Han	jiwoo.han@example.com	+82 555 184 042	South Korea	1975-10-23
43	Arman Nurpeisov	arman.nurpeisov@example.com	+7 555 254 043	Kazakhstan	1980-10-22
44	Madina Akhmetova	madina.akhmetova@example.com	+7 555 774 044	Kazakhstan	\N
45	Chyngyz Sadykov	chyngyz.sadykov@example.com	+996 700 112 045	Kyrgyzstan	2003-07-05
46	Aigul Tashtanova	aigul.tashtanova@example.com	+996 700 951 046	Kyrgyzstan	1976-05-11
47	Marat Dzhaparov	marat.dzhaparov@example.com	+996 700 369 047	Kyrgyzstan	1985-04-17
48	Sardor Yusupov	sardor.yusupov@example.com	+998 555 104 048	Uzbekistan	1973-01-25
49	Haruto Mori	haruto.mori@example.com	+81 555 529 049	Japan	1993-02-15
50	Jonas Keller	jonas.keller@example.com	+49 555 724 050	Germany	1988-08-01
51	Ulan Baktygulov	ulan.baktygulov@example.com	+996 700 228 051	\N	1964-11-04
52	Dinara Kasymova	dinara.kasymova@example.com	+996 700 567 052	Kyrgyzstan	1995-03-15
53	Hanna Vogel	hanna.vogel@example.com	+49 555 507 053	Germany	1995-10-17
54	Pawel Nowicki	pawel.nowicki@example.com	+48 555 503 054	Poland	1969-04-15
55	Begimai Osmonova	begimai.osmonova@example.com	+996 700 593 055	Kyrgyzstan	\N
56	Bektur Alymkulov	bektur.alymkulov@example.com	+996 700 163 056	Kyrgyzstan	1977-02-05
57	Oliver Whitfield	oliver.whitfield@example.com	+44 555 168 057	United Kingdom	1978-09-23
58	Altynai Duishenova	altynai.duishenova@example.com	+996 700 551 058	Kyrgyzstan	1974-07-24
59	Islam Maratov	islam.maratov@example.com	+996 700 212 059	Kyrgyzstan	1990-07-04
60	Samat Abdykadyrov	samat.abdykadyrov@example.com	+996 700 715 060	Kyrgyzstan	1964-09-18
\.


--
-- Data for Name: guide_languages; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.guide_languages (guide_id, language_id) FROM stdin;
1	1
1	2
1	3
1	4
2	1
2	2
2	3
2	5
3	1
3	2
3	3
4	1
4	2
4	4
5	1
5	2
5	3
5	5
6	1
6	2
7	1
7	2
7	3
8	1
8	2
8	3
9	1
9	2
9	3
9	4
10	1
10	2
11	1
11	3
12	1
12	2
\.


--
-- Data for Name: guides; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.guides (guide_id, full_name, phone, email, certification_level, hire_date, is_active, mentor_id) FROM stdin;
1	Bakyt Osmonov	+996 555 010 001	bakyt.osmonov@trekbase.example	master	2012-04-01	t	\N
2	Gulnara Sydykova	+996 555 010 002	gulnara.sydykova@trekbase.example	master	2013-05-15	t	\N
3	Azamat Toktogulov	+996 555 010 003	azamat.toktogulov@trekbase.example	senior	2015-03-10	t	1
4	Nurlan Abdyldaev	+996 555 010 004	nurlan.abdyldaev@trekbase.example	senior	2016-06-01	t	1
5	Cholpon Mamatova	+996 555 010 005	cholpon.mamatova@trekbase.example	senior	2016-04-20	t	2
6	Ermek Kadyrov	+996 555 010 006	ermek.kadyrov@trekbase.example	guide	2018-05-05	t	3
7	Aizada Bekova	+996 555 010 007	aizada.bekova@trekbase.example	guide	2019-03-18	t	3
8	Daniyar Asanov	+996 555 010 008	daniyar.asanov@trekbase.example	guide	2020-06-12	t	5
9	Meerim Zhumabaeva	+996 555 010 009	meerim.zhumabaeva@trekbase.example	guide	2021-04-08	t	6
10	Kubat Isakov	+996 555 010 010	kubat.isakov@trekbase.example	guide	2022-05-02	t	4
11	Aibek Moldobaev	+996 555 010 011	aibek.moldobaev@trekbase.example	assistant	2026-05-20	t	9
12	Temir Dzhumaliev	+996 555 010 012	temir.dzhumaliev@trekbase.example	guide	2017-07-07	f	2
\.


--
-- Data for Name: huts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.huts (hut_id, name, altitude_m, beds) FROM stdin;
1	Sirota Hut	2900	24
2	Ala-Kul Lake Camp	3530	20
3	Altyn-Arashan Lodge	2500	40
4	Jyrgalan Guesthouse	2300	30
5	Eki-Chat Yurt Camp	2700	18
6	Jeti-Oguz Yurt Camp	2200	28
7	Karakol Valley Camp	2550	24
8	At-Jailoo Camp	2500	26
9	South Inylchek Camp	4000	32
10	Kilemche Yurt Camp	2800	24
11	Song-Kul North Camp	3020	36
12	Tash-Rabat Yurt Camp	3200	30
13	Kurumduk Yurt Camp	3100	18
14	Ratsek Hut	3350	22
15	Chon-Kemin Guesthouse	1700	34
16	Tulpar-Kul Yurt Camp	3500	28
17	Sary-Mogul Guesthouse	2950	20
18	Besh-Tash Camp	2300	16
19	Arslanbob Guesthouse	1600	38
20	Sary-Chelek Camp	1950	20
\.


--
-- Data for Name: languages; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.languages (language_id, name) FROM stdin;
1	Kyrgyz
2	Russian
3	English
4	German
5	French
6	Korean
\.


--
-- Data for Name: payments; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.payments (payment_id, booking_id, amount, method, paid_at) FROM stdin;
1	1	220.00	cash	2026-01-16 01:52:00+05
2	2	220.00	transfer	2026-01-30 01:29:00+05
3	3	99.00	card	2026-01-31 14:28:00+05
4	5	66.00	transfer	2026-03-04 19:38:00+05
5	6	132.00	card	2026-03-04 20:55:00+05
6	7	510.00	card	2026-03-08 18:44:00+05
7	8	220.00	transfer	2026-03-09 19:52:00+05
8	9	102.00	transfer	2026-03-13 22:31:00+05
9	10	330.00	card	2026-03-15 16:41:00+05
10	11	110.00	card	2026-03-15 17:05:00+05
11	12	51.00	card	2026-03-16 11:15:00+05
12	13	110.00	card	2026-03-18 01:13:00+05
13	3	231.00	cash	2026-03-24 13:21:00+05
14	14	220.00	card	2026-03-26 01:49:00+05
15	15	220.00	card	2026-03-31 21:32:00+05
16	16	99.00	card	2026-04-02 20:23:00+05
17	16	231.00	transfer	2026-04-06 00:29:00+05
18	17	33.00	card	2026-04-06 19:47:00+05
19	18	264.00	transfer	2026-04-07 18:44:00+05
20	19	252.00	transfer	2026-04-08 16:26:00+05
21	20	220.00	card	2026-04-12 02:25:00+05
22	21	66.00	card	2026-04-13 17:56:00+05
23	22	210.00	card	2026-04-14 11:13:00+05
24	23	440.00	card	2026-04-15 12:11:00+05
25	24	560.00	transfer	2026-04-19 00:07:00+05
26	25	220.00	card	2026-04-19 13:46:00+05
27	26	165.00	cash	2026-04-19 13:56:00+05
28	27	66.00	transfer	2026-04-19 22:01:00+05
29	28	99.00	card	2026-04-20 17:32:00+05
30	29	204.00	card	2026-04-21 22:27:00+05
31	30	66.00	transfer	2026-04-21 22:29:00+05
32	21	154.00	card	2026-04-22 06:45:00+05
33	17	77.00	cash	2026-04-23 01:54:00+05
34	31	330.00	cash	2026-04-23 23:56:00+05
35	27	154.00	cash	2026-04-25 05:47:00+05
36	32	630.00	card	2026-04-25 19:50:00+05
37	33	330.00	card	2026-04-27 12:26:00+05
38	30	154.00	transfer	2026-05-01 05:07:00+05
39	34	660.00	cash	2026-05-01 16:35:00+05
40	35	153.00	card	2026-05-04 13:53:00+05
41	29	476.00	card	2026-05-06 22:24:00+05
42	36	560.00	card	2026-05-07 20:43:00+05
43	38	153.00	cash	2026-05-09 22:55:00+05
44	18	616.00	card	2026-05-11 06:17:00+05
45	40	560.00	card	2026-05-12 12:58:00+05
46	39	127.50	transfer	2026-05-12 16:00:00+05
47	41	49.50	card	2026-05-12 19:14:00+05
48	9	238.00	card	2026-05-13 16:24:00+05
49	42	495.00	transfer	2026-05-16 12:19:00+05
50	43	126.00	cash	2026-05-18 12:12:00+05
51	44	102.00	cash	2026-05-19 00:09:00+05
52	35	357.00	transfer	2026-05-19 20:45:00+05
53	45	306.00	card	2026-05-19 23:33:00+05
54	41	115.50	card	2026-05-24 05:18:00+05
55	46	210.00	transfer	2026-05-24 18:13:00+05
56	47	306.00	card	2026-05-24 22:48:00+05
57	48	189.00	card	2026-05-25 19:17:00+05
58	39	297.50	cash	2026-05-27 18:05:00+05
59	44	238.00	cash	2026-05-28 14:16:00+05
60	49	306.00	card	2026-05-29 20:20:00+05
61	19	588.00	transfer	2026-05-30 20:58:00+05
62	45	714.00	card	2026-06-02 01:05:00+05
63	47	714.00	transfer	2026-06-03 14:48:00+05
64	50	148.50	transfer	2026-06-03 15:56:00+05
65	51	280.00	transfer	2026-06-03 19:33:00+05
66	52	340.00	transfer	2026-06-08 23:47:00+05
67	53	840.00	card	2026-06-09 11:25:00+05
68	54	420.00	transfer	2026-06-10 14:17:00+05
69	56	1275.00	card	2026-06-10 19:58:00+05
70	55	148.50	card	2026-06-10 21:39:00+05
71	38	357.00	cash	2026-06-12 09:57:00+05
72	58	252.00	cash	2026-06-12 18:05:00+05
73	60	420.00	cash	2026-06-13 16:42:00+05
74	59	210.00	cash	2026-06-13 18:32:00+05
75	50	346.50	card	2026-06-13 18:56:00+05
76	48	441.00	card	2026-06-14 05:58:00+05
77	61	420.00	card	2026-06-16 12:45:00+05
78	28	231.00	card	2026-06-17 20:40:00+05
79	43	294.00	card	2026-06-21 13:36:00+05
80	62	1053.00	card	2026-06-22 15:13:00+05
81	63	680.00	card	2026-06-23 15:33:00+05
82	58	588.00	cash	2026-06-25 18:57:00+05
83	64	510.00	cash	2026-06-30 22:03:00+05
84	65	126.00	cash	2026-06-30 22:47:00+05
85	67	680.00	cash	2026-07-02 19:41:00+05
86	66	560.00	card	2026-07-03 00:54:00+05
87	68	210.00	card	2026-07-03 19:04:00+05
88	69	330.00	cash	2026-07-10 17:03:00+05
89	70	1020.00	transfer	2026-07-14 03:02:00+05
90	65	294.00	card	2026-07-16 20:06:00+05
91	71	336.00	transfer	2026-07-16 23:44:00+05
92	72	420.00	card	2026-07-18 13:04:00+05
93	73	220.00	card	2026-07-18 22:31:00+05
94	74	3510.00	transfer	2026-07-20 20:59:00+05
95	75	126.00	transfer	2026-07-22 17:08:00+05
96	62	2457.00	transfer	2026-07-27 18:45:00+05
97	77	33.00	card	2026-07-30 13:34:00+05
98	78	165.00	transfer	2026-08-01 12:11:00+05
99	79	33.00	card	2026-08-08 00:59:00+05
100	80	340.00	card	2026-08-11 23:08:00+05
101	81	220.00	transfer	2026-08-13 23:19:00+05
102	75	294.00	card	2026-08-14 11:14:00+05
103	82	420.00	card	2026-08-16 15:17:00+05
104	83	420.00	card	2026-08-18 19:43:00+05
105	84	220.00	transfer	2026-08-27 01:48:00+05
106	79	77.00	cash	2026-08-27 08:56:00+05
107	85	330.00	cash	2026-08-27 21:39:00+05
108	77	77.00	card	2026-09-11 02:22:00+05
109	86	33.00	transfer	2026-09-16 13:35:00+05
110	87	220.00	cash	2026-09-16 17:39:00+05
111	88	225.00	transfer	2026-09-23 22:03:00+05
112	89	132.00	cash	2026-09-25 14:21:00+05
113	90	33.00	transfer	2026-09-26 19:38:00+05
114	89	308.00	card	2026-09-29 13:22:00+05
115	91	54.00	card	2026-09-30 09:54:00+05
116	92	202.50	card	2026-09-30 16:10:00+05
117	93	99.00	card	2026-10-02 15:42:00+05
118	95	130.50	card	2026-10-03 22:12:00+05
119	97	90.00	transfer	2026-10-05 20:00:00+05
120	86	77.00	card	2026-10-06 07:01:00+05
121	93	231.00	transfer	2026-10-06 12:39:00+05
122	98	240.00	transfer	2026-10-11 19:23:00+05
123	99	216.00	transfer	2026-10-13 00:09:00+05
124	100	165.00	card	2026-10-13 17:14:00+05
125	90	77.00	card	2026-10-13 23:02:00+05
126	101	720.00	cash	2026-10-17 15:24:00+05
127	102	135.00	transfer	2026-10-19 21:14:00+05
128	104	540.00	cash	2026-10-22 18:30:00+05
129	105	324.00	cash	2026-10-23 14:23:00+05
130	106	495.00	transfer	2026-10-23 15:19:00+05
131	108	72.00	card	2026-10-27 19:04:00+05
132	107	67.50	transfer	2026-10-27 19:14:00+05
133	109	216.00	card	2026-10-28 16:09:00+05
134	110	120.00	transfer	2026-11-02 19:00:00+05
135	111	72.00	card	2026-11-04 18:43:00+05
136	112	108.00	transfer	2026-11-06 20:25:00+05
137	113	72.00	transfer	2026-11-07 00:24:00+05
138	114	288.00	card	2026-11-07 13:59:00+05
139	117	240.00	cash	2026-11-08 22:36:00+05
140	118	540.00	cash	2026-11-11 00:51:00+05
141	119	99.00	card	2026-11-14 22:15:00+05
142	97	210.00	cash	2026-11-15 20:03:00+05
143	121	63.00	transfer	2026-11-16 18:37:00+05
144	92	472.50	card	2026-11-18 10:38:00+05
145	123	216.00	card	2026-11-19 20:56:00+05
146	124	180.00	cash	2026-11-20 14:16:00+05
147	126	144.00	transfer	2026-11-23 01:31:00+05
148	127	54.00	transfer	2026-11-23 22:53:00+05
149	129	36.00	transfer	2026-11-27 12:00:00+05
150	130	67.50	card	2026-11-27 17:15:00+05
151	132	270.00	transfer	2026-11-28 15:25:00+05
152	133	300.00	transfer	2026-11-28 21:54:00+05
153	131	72.00	card	2026-11-28 22:10:00+05
154	134	67.50	card	2026-12-01 01:11:00+05
155	135	1458.00	card	2026-12-03 03:23:00+05
156	136	720.00	card	2026-12-04 15:18:00+05
157	137	36.00	cash	2026-12-07 21:54:00+05
158	114	672.00	card	2026-12-07 22:29:00+05
159	138	216.00	card	2026-12-08 16:49:00+05
160	139	360.00	card	2026-12-09 09:48:00+05
161	140	72.00	transfer	2026-12-12 14:29:00+05
162	134	157.50	card	2026-12-12 23:45:00+05
163	141	675.00	card	2026-12-15 02:20:00+05
164	137	84.00	card	2026-12-15 05:13:00+05
165	135	3402.00	transfer	2026-12-15 21:17:00+05
166	105	756.00	card	2026-12-15 22:08:00+05
167	143	225.00	transfer	2026-12-17 18:24:00+05
168	144	2430.00	card	2026-12-18 21:52:00+05
169	146	72.00	card	2026-12-19 13:33:00+05
170	147	135.00	transfer	2026-12-19 15:26:00+05
171	148	108.00	card	2026-12-21 18:28:00+05
\.


--
-- Data for Name: regions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.regions (region_id, name) FROM stdin;
1	Chui
2	Issyk-Kul
3	Naryn
4	Osh
5	Talas
6	Jalal-Abad
\.


--
-- Data for Name: reviews; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.reviews (booking_id, rating, comment, created_at) FROM stdin;
1	5	Wonderful views and a very patient guide.	2026-04-24 20:19:00+05
3	5	Beautiful landscape, everything went smoothly.	2026-05-13 10:26:00+05
7	4	Excellent guide, clear safety briefing.	2026-06-09 15:36:00+05
9	4	\N	2026-06-11 20:51:00+05
10	3	Enjoyable, but more breaks would help.	2026-04-20 18:24:00+05
14	5	Excellent guide, clear safety briefing.	2026-05-08 15:49:00+05
16	4	Well planned route, I would book again.	2026-04-24 18:00:00+05
17	4	\N	2026-05-07 09:13:00+05
18	4	Wonderful views and a very patient guide.	2026-05-27 15:46:00+05
20	4	The huts were clean and the food was good.	2026-05-31 20:47:00+05
21	3	Nice route, but the weather was hard.	2026-06-11 19:31:00+05
24	3	Enjoyable, but more breaks would help.	2026-06-25 08:45:00+05
29	5	\N	2026-07-10 12:46:00+05
30	4	Excellent guide, clear safety briefing.	2026-06-04 17:03:00+05
31	3	Enjoyable, but more breaks would help.	2026-07-26 10:51:00+05
34	5	Great organisation from start to finish.	2026-06-28 18:51:00+05
35	3	Enjoyable, but more breaks would help.	2026-06-18 12:17:00+05
38	5	Wonderful views and a very patient guide.	2026-08-26 17:46:00+05
40	5	Excellent guide, clear safety briefing.	2026-06-30 11:24:00+05
41	4	The yurt camp evening was unforgettable.	2026-06-30 20:28:00+05
42	4	Our guide knew every peak and every story.	2026-06-28 17:58:00+05
43	4	Wonderful views and a very patient guide.	2026-07-11 20:56:00+05
44	5	Our guide knew every peak and every story.	2026-07-18 18:49:00+05
45	4	Well planned route, I would book again.	2026-07-03 16:35:00+05
46	3	Good trek, although the huts were crowded.	2026-07-08 18:25:00+05
48	4	Well planned route, I would book again.	2026-07-15 17:48:00+05
51	5	\N	2026-08-23 20:04:00+05
52	5	Best trek of my life, thank you!	2026-07-17 12:56:00+05
58	4	Beautiful landscape, everything went smoothly.	2026-07-13 11:12:00+05
60	3	Nice route, but the weather was hard.	2026-07-16 13:36:00+05
61	3	Good trek, although the huts were crowded.	2026-09-30 13:55:00+05
64	4	Great organisation from start to finish.	2026-08-30 20:05:00+05
66	5	Friendly group and a safe pace.	2026-08-12 09:02:00+05
69	5	Best trek of my life, thank you!	2026-08-05 17:36:00+05
72	5	Our guide knew every peak and every story.	2026-09-08 20:37:00+05
73	5	Excellent guide, clear safety briefing.	2026-10-13 08:21:00+05
74	5	\N	2026-08-11 16:23:00+05
75	5	Well planned route, I would book again.	2026-09-17 17:40:00+05
77	4	Great organisation from start to finish.	2026-10-12 18:05:00+05
79	5	Beautiful landscape, everything went smoothly.	2026-11-02 10:23:00+05
80	5	Best trek of my life, thank you!	2026-09-10 13:03:00+05
81	4	Beautiful landscape, everything went smoothly.	2026-10-20 12:50:00+05
82	3	\N	2026-08-29 13:48:00+05
84	5	Wonderful views and a very patient guide.	2026-10-28 17:37:00+05
85	3	Enjoyable, but more breaks would help.	2026-10-13 14:07:00+05
86	5	Friendly group and a safe pace.	2026-10-24 15:15:00+05
87	5	Wonderful views and a very patient guide.	2026-10-25 20:02:00+05
89	2	The transfer was late and we lost half a day.	2026-10-12 09:59:00+05
90	4	The huts were clean and the food was good.	2026-10-22 14:53:00+05
93	4	Wonderful views and a very patient guide.	2026-11-02 13:20:00+05
\.


--
-- Data for Name: route_huts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.route_huts (route_id, night_number, hut_id) FROM stdin;
1	1	1
1	2	2
1	3	3
2	1	4
2	2	5
2	3	5
3	1	3
4	1	6
4	2	6
4	3	7
4	4	1
5	1	8
5	2	8
5	3	8
5	4	9
5	5	9
5	6	9
5	7	8
5	8	8
6	1	10
6	2	11
7	1	12
7	2	12
8	1	13
8	2	13
9	1	14
10	1	15
10	2	15
10	3	15
11	1	16
11	2	16
12	1	17
12	2	17
12	3	16
12	4	16
12	5	17
13	1	18
13	2	18
14	1	19
15	1	20
15	2	20
15	3	20
\.


--
-- Data for Name: routes; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.routes (route_id, region_id, name, difficulty, duration_days, distance_km, max_altitude_m, description) FROM stdin;
1	2	Ala-Kul Loop	hard	4	55.0	3900	High pass above the turquoise Ala-Kul lake, ending at the hot springs of Altyn-Arashan.
2	2	Jyrgalan Valley Trek	moderate	4	52.0	3300	Green valleys and quiet passes east of Karakol.
3	2	Altyn-Arashan Valley Walk	easy	2	28.0	2500	Riverside walk to hot springs, open in every season.
4	2	Jeti-Oguz to Karakol Valley	hard	5	64.0	3800	From the red cliffs of Jeti-Oguz over high passes to Karakol valley.
5	2	Khan Tengri Base Camp	expert	9	110.0	4100	Long glacier trek on South Inylchek with views of Khan Tengri.
6	3	Song-Kul Lake Trail	easy	3	38.0	3400	Summer pastures and yurt camps around Song-Kul lake.
7	3	Tash-Rabat to Chatyr-Kul	moderate	3	40.0	3960	From the old stone caravanserai to a remote border lake.
8	3	Kol-Suu Lake Trek	moderate	3	34.0	3550	A narrow lake between high rock walls.
9	1	Ak-Sai Glacier	hard	2	22.0	3400	Steep climb in Ala-Archa park to the Ratsek hut and the glacier.
10	1	Chon-Kemin Valley Trek	easy	4	48.0	2800	Forest and river scenery close to Bishkek.
11	4	Lenin Peak Base Camp	moderate	3	30.0	4130	Lakes, flower meadows and a view of Lenin Peak.
12	4	Alay Heights	hard	6	78.0	4185	High passes of the Alay range with wide Pamir views.
13	5	Besh-Tash Lake Trek	moderate	3	45.0	3050	Quiet valley south of Talas with a mountain lake.
14	6	Arslanbob Walnut Forest	easy	2	24.0	2100	Waterfalls and the great walnut forest.
15	6	Sary-Chelek Lake Trek	moderate	4	46.0	2450	Forest lakes of the Sary-Chelek nature reserve.
\.


--
-- Data for Name: treks; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.treks (trek_id, route_id, guide_id, start_date, price_per_person, capacity) FROM stdin;
1	14	5	2026-04-18	110.00	12
2	3	4	2026-05-02	110.00	12
3	10	6	2026-05-16	220.00	12
4	14	12	2026-05-23	110.00	14
5	9	8	2026-06-06	170.00	8
6	15	5	2026-06-13	280.00	10
7	6	4	2026-06-20	165.00	14
8	1	1	2026-06-27	340.00	10
9	8	7	2026-07-04	210.00	10
10	11	3	2026-07-04	210.00	12
11	4	9	2026-07-11	425.00	8
12	6	12	2026-07-18	165.00	14
13	1	3	2026-07-25	340.00	10
14	5	1	2026-08-01	1170.00	6
15	2	6	2026-08-08	280.00	10
16	12	2	2026-08-10	510.00	8
17	7	7	2026-08-22	210.00	10
18	1	10	2026-08-29	340.00	10
19	6	4	2026-09-05	165.00	14
20	8	8	2026-09-12	210.00	10
21	3	9	2026-10-03	110.00	12
22	14	5	2026-10-17	110.00	12
23	3	4	2027-01-09	120.00	8
24	9	8	2027-01-30	180.00	8
25	14	5	2027-03-27	120.00	12
26	3	10	2027-04-24	120.00	12
27	10	6	2027-05-08	240.00	12
28	14	9	2027-05-22	120.00	14
29	15	5	2027-06-05	300.00	10
30	9	8	2027-06-12	180.00	8
31	6	4	2027-06-19	180.00	14
32	1	1	2027-07-03	360.00	10
33	11	3	2027-07-03	225.00	12
34	8	7	2027-07-10	225.00	10
35	5	1	2027-07-24	1215.00	6
36	4	9	2027-07-24	450.00	8
37	2	6	2027-08-07	300.00	10
38	12	2	2027-08-14	540.00	8
39	1	3	2027-08-28	360.00	10
40	7	7	2027-09-11	225.00	10
\.


--
-- Name: bookings_booking_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.bookings_booking_id_seq', 150, true);


--
-- Name: customers_customer_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.customers_customer_id_seq', 60, true);


--
-- Name: guides_guide_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.guides_guide_id_seq', 12, true);


--
-- Name: huts_hut_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.huts_hut_id_seq', 20, true);


--
-- Name: languages_language_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.languages_language_id_seq', 6, true);


--
-- Name: payments_payment_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.payments_payment_id_seq', 171, true);


--
-- Name: regions_region_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.regions_region_id_seq', 6, true);


--
-- Name: routes_route_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.routes_route_id_seq', 15, true);


--
-- Name: treks_trek_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.treks_trek_id_seq', 40, true);


--
-- Name: bookings bookings_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_pkey PRIMARY KEY (booking_id);


--
-- Name: customers customers_email_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_email_key UNIQUE (email);


--
-- Name: customers customers_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_pkey PRIMARY KEY (customer_id);


--
-- Name: guide_languages guide_languages_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guide_languages
    ADD CONSTRAINT guide_languages_pkey PRIMARY KEY (guide_id, language_id);


--
-- Name: guides guides_email_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guides
    ADD CONSTRAINT guides_email_key UNIQUE (email);


--
-- Name: guides guides_phone_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guides
    ADD CONSTRAINT guides_phone_key UNIQUE (phone);


--
-- Name: guides guides_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guides
    ADD CONSTRAINT guides_pkey PRIMARY KEY (guide_id);


--
-- Name: huts huts_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.huts
    ADD CONSTRAINT huts_name_key UNIQUE (name);


--
-- Name: huts huts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.huts
    ADD CONSTRAINT huts_pkey PRIMARY KEY (hut_id);


--
-- Name: languages languages_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.languages
    ADD CONSTRAINT languages_name_key UNIQUE (name);


--
-- Name: languages languages_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.languages
    ADD CONSTRAINT languages_pkey PRIMARY KEY (language_id);


--
-- Name: payments payments_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (payment_id);


--
-- Name: regions regions_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.regions
    ADD CONSTRAINT regions_name_key UNIQUE (name);


--
-- Name: regions regions_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.regions
    ADD CONSTRAINT regions_pkey PRIMARY KEY (region_id);


--
-- Name: reviews reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.reviews
    ADD CONSTRAINT reviews_pkey PRIMARY KEY (booking_id);


--
-- Name: route_huts route_huts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.route_huts
    ADD CONSTRAINT route_huts_pkey PRIMARY KEY (route_id, night_number);


--
-- Name: routes routes_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.routes
    ADD CONSTRAINT routes_name_key UNIQUE (name);


--
-- Name: routes routes_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.routes
    ADD CONSTRAINT routes_pkey PRIMARY KEY (route_id);


--
-- Name: treks treks_one_start_per_guide; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.treks
    ADD CONSTRAINT treks_one_start_per_guide UNIQUE (guide_id, start_date);


--
-- Name: treks treks_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.treks
    ADD CONSTRAINT treks_pkey PRIMARY KEY (trek_id);


--
-- Name: idx_bookings_customer_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_bookings_customer_id ON public.bookings USING btree (customer_id);


--
-- Name: idx_bookings_trek_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_bookings_trek_id ON public.bookings USING btree (trek_id);


--
-- Name: idx_guide_languages_language_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_guide_languages_language_id ON public.guide_languages USING btree (language_id);


--
-- Name: idx_guides_mentor_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_guides_mentor_id ON public.guides USING btree (mentor_id);


--
-- Name: idx_payments_booking_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_payments_booking_id ON public.payments USING btree (booking_id);


--
-- Name: idx_route_huts_hut_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_route_huts_hut_id ON public.route_huts USING btree (hut_id);


--
-- Name: idx_routes_region_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_routes_region_id ON public.routes USING btree (region_id);


--
-- Name: idx_treks_route_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_treks_route_id ON public.treks USING btree (route_id);


--
-- Name: idx_treks_start_date; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_treks_start_date ON public.treks USING btree (start_date);


--
-- Name: guide_ratings _RETURN; Type: RULE; Schema: public; Owner: postgres
--

CREATE OR REPLACE VIEW public.guide_ratings AS
 SELECT g.guide_id,
    g.full_name,
    g.certification_level,
    g.is_active,
    count(rv.booking_id) AS review_count,
    round(avg(rv.rating), 2) AS average_rating
   FROM (((public.guides g
     LEFT JOIN public.treks t ON ((t.guide_id = g.guide_id)))
     LEFT JOIN public.bookings b ON ((b.trek_id = t.trek_id)))
     LEFT JOIN public.reviews rv ON ((rv.booking_id = b.booking_id)))
  GROUP BY g.guide_id;


--
-- Name: bookings bookings_check_capacity; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER bookings_check_capacity BEFORE INSERT OR UPDATE OF trek_id, group_size, status ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.check_trek_capacity();


--
-- Name: reviews reviews_check_booking; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER reviews_check_booking BEFORE INSERT OR UPDATE OF booking_id ON public.reviews FOR EACH ROW EXECUTE FUNCTION public.check_review_booking();


--
-- Name: treks treks_check_capacity; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER treks_check_capacity BEFORE UPDATE OF capacity ON public.treks FOR EACH ROW EXECUTE FUNCTION public.check_capacity_change();


--
-- Name: bookings bookings_customer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(customer_id) ON DELETE RESTRICT;


--
-- Name: bookings bookings_trek_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_trek_id_fkey FOREIGN KEY (trek_id) REFERENCES public.treks(trek_id) ON DELETE RESTRICT;


--
-- Name: guide_languages guide_languages_guide_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guide_languages
    ADD CONSTRAINT guide_languages_guide_id_fkey FOREIGN KEY (guide_id) REFERENCES public.guides(guide_id) ON DELETE CASCADE;


--
-- Name: guide_languages guide_languages_language_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guide_languages
    ADD CONSTRAINT guide_languages_language_id_fkey FOREIGN KEY (language_id) REFERENCES public.languages(language_id) ON DELETE RESTRICT;


--
-- Name: guides guides_mentor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.guides
    ADD CONSTRAINT guides_mentor_id_fkey FOREIGN KEY (mentor_id) REFERENCES public.guides(guide_id) ON DELETE SET NULL;


--
-- Name: payments payments_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.bookings(booking_id) ON DELETE RESTRICT;


--
-- Name: reviews reviews_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.reviews
    ADD CONSTRAINT reviews_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.bookings(booking_id) ON DELETE CASCADE;


--
-- Name: route_huts route_huts_hut_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.route_huts
    ADD CONSTRAINT route_huts_hut_id_fkey FOREIGN KEY (hut_id) REFERENCES public.huts(hut_id) ON DELETE RESTRICT;


--
-- Name: route_huts route_huts_route_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.route_huts
    ADD CONSTRAINT route_huts_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.routes(route_id) ON DELETE CASCADE;


--
-- Name: routes routes_region_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.routes
    ADD CONSTRAINT routes_region_id_fkey FOREIGN KEY (region_id) REFERENCES public.regions(region_id) ON DELETE RESTRICT;


--
-- Name: treks treks_guide_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.treks
    ADD CONSTRAINT treks_guide_id_fkey FOREIGN KEY (guide_id) REFERENCES public.guides(guide_id) ON DELETE RESTRICT;


--
-- Name: treks treks_route_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.treks
    ADD CONSTRAINT treks_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.routes(route_id) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--

\unrestrict PZEcOePiCrCghyi53gSvf7XeZRHuaM9gdcrsqImDiWYwwq2otOoxnxT1NyHknbP

