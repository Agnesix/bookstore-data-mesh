--
-- PostgreSQL database dump
--

\restrict pkTj3f5h6JFKVduhWbVNIwdBBo9xTAfY872eLTst453mv6WDyD7w7Kuf7wN7bOs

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

--
-- Name: warehouse; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA warehouse;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: author; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.author (
    idauthor integer NOT NULL,
    name1 character varying(20) NOT NULL,
    name2 character varying(20),
    surname character varying(30) NOT NULL
);


--
-- Name: authorship; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.authorship (
    fk_book character varying(17) NOT NULL,
    fk_author integer NOT NULL
);


--
-- Name: bill; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bill (
    billnumber character varying(15) NOT NULL,
    issuedate timestamp without time zone NOT NULL,
    paymentdate timestamp without time zone NOT NULL,
    place character varying(50) NOT NULL,
    payment character varying(15) NOT NULL,
    fk_salesperson character varying(11) NOT NULL,
    fk_bookstore integer NOT NULL
);


--
-- Name: book; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.book (
    isbn character varying(17) NOT NULL,
    title character varying(30) NOT NULL,
    genre character varying(15) NOT NULL
);


--
-- Name: booksale; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.booksale (
    fk_book character varying(17) NOT NULL,
    fk_bill character varying(15) NOT NULL,
    price numeric(6,2) NOT NULL,
    numberofcopies integer NOT NULL
);


--
-- Name: bookstore; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bookstore (
    identificationnumber integer NOT NULL,
    name character varying(25) NOT NULL
);


--
-- Name: salesperson; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.salesperson (
    pin character varying(11) NOT NULL,
    name character varying(15) NOT NULL,
    surname character varying(30) NOT NULL
);


--
-- Name: dim_book; Type: TABLE; Schema: warehouse; Owner: -
--

CREATE TABLE warehouse.dim_book (
    book_key character varying(17) NOT NULL,
    title character varying(100),
    genre character varying(50)
);


--
-- Name: dim_date; Type: TABLE; Schema: warehouse; Owner: -
--

CREATE TABLE warehouse.dim_date (
    date_key date NOT NULL,
    year integer,
    month integer,
    quarter integer,
    day_name character varying(20)
);


--
-- Name: fact_sales; Type: TABLE; Schema: warehouse; Owner: -
--

CREATE TABLE warehouse.fact_sales (
    sale_id integer NOT NULL,
    book_key character varying(17),
    date_key date,
    quantity integer,
    total_revenue numeric(12,2)
);


--
-- Name: fact_sales_sale_id_seq; Type: SEQUENCE; Schema: warehouse; Owner: -
--

CREATE SEQUENCE warehouse.fact_sales_sale_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: fact_sales_sale_id_seq; Type: SEQUENCE OWNED BY; Schema: warehouse; Owner: -
--

ALTER SEQUENCE warehouse.fact_sales_sale_id_seq OWNED BY warehouse.fact_sales.sale_id;


--
-- Name: fact_sales sale_id; Type: DEFAULT; Schema: warehouse; Owner: -
--

ALTER TABLE ONLY warehouse.fact_sales ALTER COLUMN sale_id SET DEFAULT nextval('warehouse.fact_sales_sale_id_seq'::regclass);


--
-- Data for Name: author; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.author (idauthor, name1, name2, surname) FROM stdin;
1	Shery	Denita	Dietrich
2	Cruz		Luettgen
3	Tonita		Robertson
4	Donya	Apryl	Ryan
151	Hassie	Ernestina	Bernier
890	Alexander	Lisette	Schmitt
481	Anya	Randee	Weissnat
639	Rodger	Tabatha	Hintz
967	Antoinette	Lanette	Alexander
356	Twyla	Hermine	Braun
227	Jospeh		Kutch
57	Leona	Devora	Lopez
310	Hugh	Iluminada	Murray
838	Twana	Noel	Kautzer
415	Yuonne	Kendrick	Martinez
405	Lesia	Mathew	Spinka
71	Valeri	Tony	Heathcote
822	Matt		Lubowitz
606	Carlotta		Kuphal
193	Elissa	Delaine	Jewess
992	Josephina	Andre	Wheeler
915	Jessia	Buford	Bernier
491	Alvin	Karie	Parker
\.


--
-- Data for Name: authorship; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.authorship (fk_book, fk_author) FROM stdin;
972-13-4684-165-0	151
972-13-4684-165-0	2
972-13-4684-165-0	890
4-29-4099-07659-4	481
4-29-4099-07659-4	639
4-29-4099-07659-4	967
83-79-1705-2813-4	356
89-00-858-09903-7	227
89-00-858-09903-7	57
967-28-6462-322-1	310
967-28-6462-322-1	838
956-77-2495-342-9	415
83-28-1590-9153-4	405
83-28-1590-9153-4	71
83-28-1590-9153-4	822
979-17-4961-312-3	606
950-47-6256-981-6	193
9979-08-5168-87-7	992
9979-08-5168-87-7	915
9979-08-5168-87-7	491
\.


--
-- Data for Name: bill; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.bill (billnumber, issuedate, paymentdate, place, payment, fk_salesperson, fk_bookstore) FROM stdin;
1/11/2011	2011-11-12 20:19:52	2011-11-12 20:19:52	right	check	85122492593	35
1/05/2013	2013-05-25 00:19:39	2013-05-25 00:19:39	main	card	79030528372	1
1/07/2006	2006-07-26 14:16:59	2006-07-26 14:16:59	left	card	78020983832	37
1/09/1997	1997-09-03 23:27:40	1997-09-05 12:31:16	exit	cash	65022395796	38
1/06/2012	2012-06-08 08:08:47	2012-06-08 08:08:47	island	card	87103031139	57
1/09/2012	2012-09-02 13:10:33	2012-09-02 13:10:33	island	check	87052268514	78
1/01/2014	2014-01-28 19:46:12	2014-01-28 19:46:12	island	cash	70080649699	65
2/01/2014	2014-01-16 23:01:53	2014-01-19 13:42:47	info	cash	65022395796	38
1/04/2012	2012-04-29 22:18:13	2012-04-29 22:18:13	island	card	68063041530	69
1/01/2015	2015-01-25 02:09:01	2015-01-25 02:09:01	island	check	84082163132	71
1/03/2012	2012-03-29 00:28:31	2012-03-29 00:28:31	windows	card	62100793831	76
1/10/2011	2011-10-15 17:10:27	2011-10-17 06:11:52	island	cash	78040294259	29
1/08/2009	2009-08-09 15:05:30	2009-08-09 15:05:30	exit	check	63072154677	51
1/02/2000	2000-02-27 04:45:46	2000-02-27 04:45:46	main	check	68022008211	33
2/03/2012	2012-03-06 11:31:07	2012-03-07 17:07:24	exit	cash	90062913330	52
1/04/2014	2014-04-23 12:37:18	2014-04-23 12:37:18	wall	card	87061928278	100
1/12/2012	2012-12-05 05:05:34	2012-12-05 05:05:34	main	card	90100107914	86
1/02/2011	2011-02-04 15:38:03	2011-02-05 14:05:36	left	card	71111544934	98
1/03/2009	2009-03-31 09:44:22	2009-03-31 09:44:22	wall	check	86072932759	70
1/03/2011	2011-03-14 06:44:18	2011-03-15 12:55:16	wall	cash	85032354334	72
\.


--
-- Data for Name: book; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.book (isbn, title, genre) FROM stdin;
972-13-4684-165-0	The Past of the Butterfly	drama
4-29-4099-07659-4	Sucking Hunter	other
83-79-1705-2813-4	Lonely Force	history
89-00-858-09903-7	The Sucking Nobody	drama
967-28-6462-322-1	The Kissing Witches	informatics
956-77-2495-342-9	Flames in the Light	fantasy
83-28-1590-9153-4	Wind of Years	album
979-17-4961-312-3	The Something's Luck	drama
950-47-6256-981-6	The Kissing Winter	history
9979-08-5168-87-7	Heart of Predator	encyclopedia
99915-79-5017-6-2	Souls in the Healing	drama
99951-37-6881-2-4	Black Guardian	album
950-09-327-0647-0	The Someone of the Secrets	fantasy
93-02-1462-7709-4	The Danger's Petals	language
10-74-9172-6128-8	The Only Return	poetry
4-26-2783-64167-0	Trainer of Abyss	drama
93-68-6061-0014-2	The Twins of the Sliver	fantasy
93-60-5525-5726-1	The Healing of the Voyages	language
979-97-7881-849-6	The Servants's Mists	drama
5-30-3700-08508-1	Ships in the Tales	fantasy
85-87-1234-4338-4	Moon of Destruction	other
4-83-8866-46344-8	Trainer of Stone	magazine
91-56-9735-9003-7	Angel of Door	other
10-69-1517-0910-8	Ragged Men	album
91-61-2822-6118-9	Lost Witch	other
90-96-6721-7227-4	The Each Illusion	informatics
952-08-1633-785-9	The Light's Consort	drama
2-63-7558-84943-8	The Flames of the Tears	history
987-34-716-9766-1	Voyagers in the Streams	encyclopedia
94-32-8027-3629-7	Playful Sword	encyclopedia
99937-96-5346-6-0	The Legacy's Healing	history
2-08-1296-95073-2	The Lord of the Destiny	language
5-78-2307-72551-2	The Tale of the Game	album
85-50-757-89279-8	Thief in the Gate	history
\.


--
-- Data for Name: booksale; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.booksale (fk_book, fk_bill, price, numberofcopies) FROM stdin;
4-26-2783-64167-0	1/11/2011	84.37	6
93-68-6061-0014-2	1/11/2011	174.41	6
93-60-5525-5726-1	1/11/2011	229.38	7
979-97-7881-849-6	1/11/2011	17.88	5
5-30-3700-08508-1	1/11/2011	48.81	1
85-87-1234-4338-4	1/05/2013	109.36	10
4-83-8866-46344-8	1/05/2013	11.52	4
91-56-9735-9003-7	1/05/2013	173.13	3
10-69-1517-0910-8	1/05/2013	195.30	8
91-61-2822-6118-9	1/05/2013	134.67	6
90-96-6721-7227-4	1/05/2013	193.31	6
952-08-1633-785-9	1/05/2013	24.54	8
972-13-4684-165-0	1/05/2013	41.67	9
2-63-7558-84943-8	1/05/2013	139.10	4
987-34-716-9766-1	1/07/2006	115.53	8
94-32-8027-3629-7	1/07/2006	13.94	3
99937-96-5346-6-0	1/07/2006	74.81	7
2-08-1296-95073-2	1/07/2006	175.27	7
5-78-2307-72551-2	1/07/2006	71.28	6
85-50-757-89279-8	1/07/2006	18.30	8
\.


--
-- Data for Name: bookstore; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.bookstore (identificationnumber, name) FROM stdin;
1	Birth Think
35	Pod Way
37	Mountain Sex
38	Savior Planner
57	Voyages Ability
78	Windows Platform
65	Flight Mentor
69	Person Platform
71	Advanced Emerald
76	Door Drop
29	Rings Sphere
51	Technology Person
33	Illusion Drop
52	Predator Analysis
100	Birth Secure
86	Eyes Innovation
98	Eye Coaching
70	Talent Secret
72	Concept Dragon
\.


--
-- Data for Name: salesperson; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.salesperson (pin, name, surname) FROM stdin;
85122492593	Lilia	Brown
79030528372	Angelina	Peterson
78020983832	So	Fritsch
65022395796	Janina	Sawayn
87103031139	Cathy	Schuppe
87052268514	Cherilyn	Meyer
70080649699	Philomena	Chavez
68063041530	Rosalinda	Morgan
84082163132	Hellen	Fahey
62100793831	Wai	Funk
78040294259	Winona	Donnelly
63072154677	Garrett	Olson
68022008211	Porfirio	Kulas
90062913330	Darrick	Predovic
87061928278	Carolyn	Morales
90100107914	Rolanda	Ruiz
71111544934	Abraham	Hunter
86072932759	Veda	Bowman
85032354334	Skye	Kertzmann
\.


--
-- Data for Name: dim_book; Type: TABLE DATA; Schema: warehouse; Owner: -
--

COPY warehouse.dim_book (book_key, title, genre) FROM stdin;
972-13-4684-165-0	The Past of the Butterfly	drama
4-29-4099-07659-4	Sucking Hunter	other
83-79-1705-2813-4	Lonely Force	history
89-00-858-09903-7	The Sucking Nobody	drama
967-28-6462-322-1	The Kissing Witches	informatics
956-77-2495-342-9	Flames in the Light	fantasy
83-28-1590-9153-4	Wind of Years	album
979-17-4961-312-3	The Something's Luck	drama
950-47-6256-981-6	The Kissing Winter	history
9979-08-5168-87-7	Heart of Predator	encyclopedia
99915-79-5017-6-2	Souls in the Healing	drama
99951-37-6881-2-4	Black Guardian	album
950-09-327-0647-0	The Someone of the Secrets	fantasy
93-02-1462-7709-4	The Danger's Petals	language
10-74-9172-6128-8	The Only Return	poetry
4-26-2783-64167-0	Trainer of Abyss	drama
93-68-6061-0014-2	The Twins of the Sliver	fantasy
93-60-5525-5726-1	The Healing of the Voyages	language
979-97-7881-849-6	The Servants's Mists	drama
5-30-3700-08508-1	Ships in the Tales	fantasy
85-87-1234-4338-4	Moon of Destruction	other
4-83-8866-46344-8	Trainer of Stone	magazine
91-56-9735-9003-7	Angel of Door	other
10-69-1517-0910-8	Ragged Men	album
91-61-2822-6118-9	Lost Witch	other
90-96-6721-7227-4	The Each Illusion	informatics
952-08-1633-785-9	The Light's Consort	drama
2-63-7558-84943-8	The Flames of the Tears	history
987-34-716-9766-1	Voyagers in the Streams	encyclopedia
94-32-8027-3629-7	Playful Sword	encyclopedia
99937-96-5346-6-0	The Legacy's Healing	history
2-08-1296-95073-2	The Lord of the Destiny	language
5-78-2307-72551-2	The Tale of the Game	album
85-50-757-89279-8	Thief in the Gate	history
\.


--
-- Data for Name: dim_date; Type: TABLE DATA; Schema: warehouse; Owner: -
--

COPY warehouse.dim_date (date_key, year, month, quarter, day_name) FROM stdin;
2014-01-16	2014	1	1	Thursday 
2011-03-14	2011	3	1	Monday   
2012-12-05	2012	12	4	Wednesday
2012-04-29	2012	4	2	Sunday   
2006-07-26	2006	7	3	Wednesday
2014-01-28	2014	1	1	Tuesday  
2015-01-25	2015	1	1	Sunday   
2011-10-15	2011	10	4	Saturday 
2012-09-02	2012	9	3	Sunday   
2009-08-09	2009	8	3	Sunday   
2014-04-23	2014	4	2	Wednesday
2011-11-12	2011	11	4	Saturday 
2012-03-06	2012	3	1	Tuesday  
2013-05-25	2013	5	2	Saturday 
2000-02-27	2000	2	1	Sunday   
2012-03-29	2012	3	1	Thursday 
2009-03-31	2009	3	1	Tuesday  
1997-09-03	1997	9	3	Wednesday
2012-06-08	2012	6	2	Friday   
2011-02-04	2011	2	1	Friday   
\.


--
-- Data for Name: fact_sales; Type: TABLE DATA; Schema: warehouse; Owner: -
--

COPY warehouse.fact_sales (sale_id, book_key, date_key, quantity, total_revenue) FROM stdin;
1	4-26-2783-64167-0	2011-11-12	6	506.22
2	93-68-6061-0014-2	2011-11-12	6	1046.46
3	93-60-5525-5726-1	2011-11-12	7	1605.66
4	979-97-7881-849-6	2011-11-12	5	89.40
5	5-30-3700-08508-1	2011-11-12	1	48.81
6	85-87-1234-4338-4	2013-05-25	10	1093.60
7	4-83-8866-46344-8	2013-05-25	4	46.08
8	91-56-9735-9003-7	2013-05-25	3	519.39
9	10-69-1517-0910-8	2013-05-25	8	1562.40
10	91-61-2822-6118-9	2013-05-25	6	808.02
11	90-96-6721-7227-4	2013-05-25	6	1159.86
12	952-08-1633-785-9	2013-05-25	8	196.32
13	972-13-4684-165-0	2013-05-25	9	375.03
14	2-63-7558-84943-8	2013-05-25	4	556.40
15	987-34-716-9766-1	2006-07-26	8	924.24
16	94-32-8027-3629-7	2006-07-26	3	41.82
17	99937-96-5346-6-0	2006-07-26	7	523.67
18	2-08-1296-95073-2	2006-07-26	7	1226.89
19	5-78-2307-72551-2	2006-07-26	6	427.68
20	85-50-757-89279-8	2006-07-26	8	146.40
\.


--
-- Name: fact_sales_sale_id_seq; Type: SEQUENCE SET; Schema: warehouse; Owner: -
--

SELECT pg_catalog.setval('warehouse.fact_sales_sale_id_seq', 20, true);


--
-- Name: author author_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.author
    ADD CONSTRAINT author_pkey PRIMARY KEY (idauthor);


--
-- Name: authorship authorship_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authorship
    ADD CONSTRAINT authorship_pkey PRIMARY KEY (fk_book, fk_author);


--
-- Name: bill bill_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bill
    ADD CONSTRAINT bill_pkey PRIMARY KEY (billnumber);


--
-- Name: book book_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.book
    ADD CONSTRAINT book_pkey PRIMARY KEY (isbn);


--
-- Name: booksale booksale_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booksale
    ADD CONSTRAINT booksale_pkey PRIMARY KEY (fk_book, fk_bill);


--
-- Name: bookstore bookstore_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookstore
    ADD CONSTRAINT bookstore_pkey PRIMARY KEY (identificationnumber);


--
-- Name: salesperson salesperson_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salesperson
    ADD CONSTRAINT salesperson_pkey PRIMARY KEY (pin);


--
-- Name: dim_book dim_book_pkey; Type: CONSTRAINT; Schema: warehouse; Owner: -
--

ALTER TABLE ONLY warehouse.dim_book
    ADD CONSTRAINT dim_book_pkey PRIMARY KEY (book_key);


--
-- Name: dim_date dim_date_pkey; Type: CONSTRAINT; Schema: warehouse; Owner: -
--

ALTER TABLE ONLY warehouse.dim_date
    ADD CONSTRAINT dim_date_pkey PRIMARY KEY (date_key);


--
-- Name: fact_sales fact_sales_pkey; Type: CONSTRAINT; Schema: warehouse; Owner: -
--

ALTER TABLE ONLY warehouse.fact_sales
    ADD CONSTRAINT fact_sales_pkey PRIMARY KEY (sale_id);


--
-- Name: authorship authorship_fk_author_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authorship
    ADD CONSTRAINT authorship_fk_author_fkey FOREIGN KEY (fk_author) REFERENCES public.author(idauthor);


--
-- Name: authorship authorship_fk_book_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authorship
    ADD CONSTRAINT authorship_fk_book_fkey FOREIGN KEY (fk_book) REFERENCES public.book(isbn);


--
-- Name: bill bill_fk_bookstore_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bill
    ADD CONSTRAINT bill_fk_bookstore_fkey FOREIGN KEY (fk_bookstore) REFERENCES public.bookstore(identificationnumber);


--
-- Name: bill bill_fk_salesperson_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bill
    ADD CONSTRAINT bill_fk_salesperson_fkey FOREIGN KEY (fk_salesperson) REFERENCES public.salesperson(pin);


--
-- Name: booksale booksale_fk_bill_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booksale
    ADD CONSTRAINT booksale_fk_bill_fkey FOREIGN KEY (fk_bill) REFERENCES public.bill(billnumber);


--
-- Name: booksale booksale_fk_book_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booksale
    ADD CONSTRAINT booksale_fk_book_fkey FOREIGN KEY (fk_book) REFERENCES public.book(isbn);


--
-- Name: fact_sales fact_sales_book_key_fkey; Type: FK CONSTRAINT; Schema: warehouse; Owner: -
--

ALTER TABLE ONLY warehouse.fact_sales
    ADD CONSTRAINT fact_sales_book_key_fkey FOREIGN KEY (book_key) REFERENCES warehouse.dim_book(book_key);


--
-- Name: fact_sales fact_sales_date_key_fkey; Type: FK CONSTRAINT; Schema: warehouse; Owner: -
--

ALTER TABLE ONLY warehouse.fact_sales
    ADD CONSTRAINT fact_sales_date_key_fkey FOREIGN KEY (date_key) REFERENCES warehouse.dim_date(date_key);


--
-- PostgreSQL database dump complete
--

\unrestrict pkTj3f5h6JFKVduhWbVNIwdBBo9xTAfY872eLTst453mv6WDyD7w7Kuf7wN7bOs

