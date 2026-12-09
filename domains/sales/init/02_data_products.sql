-- =====================================================================
-- Domain: SALES | Data products (schema "dp")
-- ---------------------------------------------------------------------
-- Schema "dp" is the public interface of the domain. Consumers only see what is defined here.
-- Descriptions of the products and their columns are NOT written here. They live
-- in the data contracts (domains/sales/products/*/datacontract.odcs.yaml);
-- the contract_descriptions job copies them into the database (COMMENT ON),
-- so there is only one source of descriptions.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS dp;
COMMENT ON SCHEMA dp IS 'Data products of the Sales domain (public interface).';

-- Book catalogue with authors
CREATE VIEW dp.books AS
SELECT b.isbn,
       b.title,
       b.genre,
       string_agg(concat_ws(' ', a.name1, nullif(a.name2, ''), a.surname), ', '
           ORDER BY a.surname)
           FILTER (WHERE a.idauthor IS NOT NULL) AS authors
FROM public.book b
         LEFT JOIN public.authorship au ON au.fk_book = b.isbn
         LEFT JOIN public.author a      ON a.idauthor = au.fk_author
GROUP BY b.isbn, b.title, b.genre;

-- Sales lines: one row = one book on one bill
-- The seller's PIN (personal data) stays inside the domain: the view shows a
-- pseudonym from this mapping table, numbered in md5(pin) order so it reveals nothing.
CREATE TABLE public.seller_pseudonym
(
    seller_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pin character varying(11) NOT NULL UNIQUE REFERENCES public.salesperson (pin)
);
INSERT INTO public.seller_pseudonym (pin) SELECT pin FROM public.salesperson ORDER BY md5(pin);

CREATE VIEW dp.sales_lines AS
SELECT bi.billnumber                AS bill_number,
       bi.issuedate::date           AS sale_date,
    bs.fk_book                   AS isbn,
       b.title,
       b.genre,
       bs.numberofcopies            AS copies,
       bs.price                     AS unit_price,
       bs.price * bs.numberofcopies AS revenue,
       bi.payment                   AS payment_method,
       st.name                      AS bookstore,
       sp.seller_id
FROM public.booksale bs
         JOIN public.bill bi      ON bi.billnumber = bs.fk_bill
         JOIN public.book b       ON b.isbn = bs.fk_book
         JOIN public.bookstore st ON st.identificationnumber = bi.fk_bookstore
         JOIN public.seller_pseudonym sp ON sp.pin = bi.fk_salesperson;

-- Total sales per book
CREATE VIEW dp.sales_by_book AS
SELECT isbn, title, genre,
       sum(copies)                 AS copies_sold,
       sum(revenue)                AS revenue,
       count(DISTINCT bill_number) AS bills
FROM dp.sales_lines
GROUP BY isbn, title, genre;

-- Monthly sales
CREATE VIEW dp.sales_monthly AS
SELECT date_trunc('month', sale_date)::date AS month,
       sum(copies)                          AS copies_sold,
       sum(revenue)                         AS revenue,
       count(DISTINCT bill_number)          AS bills
FROM dp.sales_lines
GROUP BY 1;

-- Descriptions of internal tables (shown in the catalogue as "internal")
COMMENT ON TABLE public.book          IS 'Operational system: books.';
COMMENT ON TABLE public.author        IS 'Operational system: authors.';
COMMENT ON TABLE public.authorship    IS 'Operational system: book-author link.';
COMMENT ON TABLE public.bill          IS 'Operational system: bills.';
COMMENT ON TABLE public.booksale      IS 'Operational system: bill lines.';
COMMENT ON TABLE public.bookstore     IS 'Operational system: bookstores.';
COMMENT ON TABLE public.salesperson   IS 'Operational system: salespeople.';
