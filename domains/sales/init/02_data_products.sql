-- =====================================================================
-- Domain: SALES | Data products (schema "dp")
-- ---------------------------------------------------------------------
-- Schema "dp" is the public interface of the domain. Consumers only see what is defined here.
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
COMMENT ON VIEW dp.books IS 'Book catalogue: ISBN, title, genre and authors.';

-- Sales lines: one row = one book on one bill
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
       bi.fk_salesperson            AS salesperson_pin
FROM public.booksale bs
         JOIN public.bill bi      ON bi.billnumber = bs.fk_bill
         JOIN public.book b       ON b.isbn = bs.fk_book
         JOIN public.bookstore st ON st.identificationnumber = bi.fk_bookstore;
COMMENT ON VIEW dp.sales_lines IS 'Sales lines: book, bill, date, number of copies and revenue.';
COMMENT ON COLUMN dp.sales_lines.revenue IS 'Line revenue = unit price x number of copies.';

-- Total sales per book
CREATE VIEW dp.sales_by_book AS
SELECT isbn, title, genre,
       sum(copies)                 AS copies_sold,
       sum(revenue)                AS revenue,
       count(DISTINCT bill_number) AS bills
FROM dp.sales_lines
GROUP BY isbn, title, genre;
COMMENT ON VIEW dp.sales_by_book IS 'Total sales per book: copies, revenue and number of bills.';

-- Monthly sales
CREATE VIEW dp.sales_monthly AS
SELECT date_trunc('month', sale_date)::date AS month,
       sum(copies)                          AS copies_sold,
       sum(revenue)                         AS revenue,
       count(DISTINCT bill_number)          AS bills
FROM dp.sales_lines
GROUP BY 1;
COMMENT ON VIEW dp.sales_monthly IS 'Sales aggregated by month.';

-- Descriptions of internal tables (shown in the catalogue as "internal")
COMMENT ON TABLE public.book          IS 'Operational system: books.';
COMMENT ON TABLE public.author        IS 'Operational system: authors.';
COMMENT ON TABLE public.authorship    IS 'Operational system: book-author link.';
COMMENT ON TABLE public.bill          IS 'Operational system: bills.';
COMMENT ON TABLE public.booksale      IS 'Operational system: bill lines.';
COMMENT ON TABLE public.bookstore     IS 'Operational system: bookstores.';
COMMENT ON TABLE public.salesperson   IS 'Operational system: salespeople.';
COMMENT ON TABLE warehouse.fact_sales IS 'Internal star schema: sales facts.';
COMMENT ON TABLE warehouse.dim_book   IS 'Internal star schema: book dimension (book_key = ISBN).';
COMMENT ON TABLE warehouse.dim_date   IS 'Internal star schema: date dimension.';