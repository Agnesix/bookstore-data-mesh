-- Domain: INVENTORY | Operational system (pg_dump; internal schema "public").

--
-- PostgreSQL database dump
--

\restrict sHg4NZnpO8SmE88wfbvrm1DQdfgEKW7s2xGmrpLgTtFE52wbSaEexRwR4EN0fpu

-- Dumped from database version 15.17 (Debian 15.17-1.pgdg13+1)
-- Dumped by pg_dump version 15.17 (Debian 15.17-1.pgdg13+1)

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

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: stock_levels; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_levels (
    isbn character varying(17),
    quantity_in_stock integer
);


--
-- Data for Name: stock_levels; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.stock_levels (isbn, quantity_in_stock) FROM stdin;
972-13-4684-165-0	12
4-29-4099-07659-4	5
83-79-1705-2813-4	24
89-00-858-09903-7	0
967-28-6462-322-1	15
956-77-2495-342-9	8
83-28-1590-9153-4	3
979-17-4961-312-3	21
950-47-6256-981-6	7
9979-08-5168-87-7	11
99915-79-5017-6-2	4
99951-37-6881-2-4	30
950-09-327-0647-0	1
93-02-1462-7709-4	18
10-74-9172-6128-8	9
\.


--
-- PostgreSQL database dump complete
--

\unrestrict sHg4NZnpO8SmE88wfbvrm1DQdfgEKW7s2xGmrpLgTtFE52wbSaEexRwR4EN0fpu

