-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 5: data products (schema dp)
-- ---------------------------------------------------------------------
-- The public interface of the warehouse. Consumers (analyst_ro) see only
-- these views, never the star schema (dw) or staging. The seller's PIN is
-- not published: analytics does not need it (sensitive personal data).
--
-- Views are recreated on every run; read access for analyst_ro / web_anon
-- comes from ALTER DEFAULT PRIVILEGES in platform/postgres/99_roles.sh.
-- =====================================================================

DROP VIEW IF EXISTS dp.author_sales_monthly, dp.bookstore_sales_monthly,
                    dp.seller_sales_monthly, dp.book_sales;

-- ---------------------------------------------------------------------
-- One wide table: every sale with all dimensions spelled out
-- ---------------------------------------------------------------------
CREATE VIEW dp.book_sales AS
SELECT f.transaction_no                 AS bill_number,
       sd.calendar_date                 AS sale_date,
       sd.year,
       sd.month,
       sd.month_no,
       sd.day_of_week,
       sd.working_day,
       sd.vacation,
       sd.holiday,
       sd.before_holiday_day,
       pd.calendar_date                 AS payment_date,
       t.hour,
       t.time_of_day,
       b.isbn,
       b.title,
       b.genre,
       b.price_category,
       s.seller_key                     AS seller_id,
       s.name_and_surname               AS seller,
       s.age_category                   AS seller_age_category,
       s.education                      AS seller_education,
       s.employment_position            AS seller_position,
       s.work_experience                AS seller_work_experience,
       st.bookstore_name                AS bookstore,
       st.city,
       st.province,
       st.size_category                 AS bookstore_size,
       j.position                       AS checkout_position,
       j.type_of_payment                AS payment_method,
       f.amount                         AS copies,
       f.revenue,
       f.purchase_price,
       f.profit
FROM dw.fact_book_sale f
JOIN dw.dim_date sd        ON sd.date_key = f.sale_date_key
JOIN dw.dim_date pd        ON pd.date_key = f.payment_date_key
JOIN dw.dim_time t         ON t.time_key = f.time_key
JOIN dw.dim_book b         ON b.book_key = f.book_key
JOIN dw.dim_junk j         ON j.junk_key = f.junk_key
LEFT JOIN dw.dim_seller s     ON s.seller_key = f.seller_key
LEFT JOIN dw.dim_bookstore st ON st.bookstore_key = s.bookstore_key;
COMMENT ON VIEW dp.book_sales IS 'Every book sale (bill line) with date, time, book, seller, bookstore and payment attributes. Full history of the Sales domain.';
COMMENT ON COLUMN dp.book_sales.price_category IS 'occasion (< 20), cheap (< 50), typical (< 90), expensive (< 150), absurd (>= 150).';
COMMENT ON COLUMN dp.book_sales.revenue IS 'Paid by the customer: unit price x copies.';
COMMENT ON COLUMN dp.book_sales.purchase_price IS 'Paid to the publisher: revenue / 1.07.';
COMMENT ON COLUMN dp.book_sales.profit IS 'Bookstore margin (7%): revenue - purchase_price.';
COMMENT ON COLUMN dp.book_sales.before_holiday_day IS 'Filled on the day before a holiday, e.g. "tomorrow is Christmas".';
COMMENT ON COLUMN dp.book_sales.seller_id IS 'Warehouse identifier of the seller (the personal identification number is not published).';

-- ---------------------------------------------------------------------
-- Aggregates for the most common questions
-- ---------------------------------------------------------------------
CREATE VIEW dp.seller_sales_monthly AS
SELECT date_trunc('month', sale_date)::date AS month,
       seller_id, seller, seller_position, bookstore,
       count(DISTINCT bill_number)          AS bills,
       sum(copies)                          AS copies_sold,
       sum(revenue)                         AS revenue,
       sum(profit)                          AS profit
FROM dp.book_sales
GROUP BY 1, 2, 3, 4, 5;
COMMENT ON VIEW dp.seller_sales_monthly IS 'Sales and profit per seller and month.';

CREATE VIEW dp.bookstore_sales_monthly AS
SELECT date_trunc('month', sale_date)::date AS month,
       bookstore, city, province, bookstore_size,
       count(DISTINCT bill_number)          AS bills,
       sum(copies)                          AS copies_sold,
       sum(revenue)                         AS revenue,
       sum(profit)                          AS profit
FROM dp.book_sales
GROUP BY 1, 2, 3, 4, 5;
COMMENT ON VIEW dp.bookstore_sales_monthly IS 'Sales and profit per bookstore and month (with city, province and size).';

-- A book with several authors counts for each of them, so copies cannot be summed across authors.
CREATE VIEW dp.author_sales_monthly AS
SELECT date_trunc('month', sd.calendar_date)::date AS month,
       a.author_key                             AS author_id,
       a.name_and_surname                       AS author,
       count(DISTINCT b.isbn)                   AS titles_sold,
       sum(f.amount)                            AS copies_sold
FROM dw.fact_book_sale f
JOIN dw.dim_date sd         ON sd.date_key = f.sale_date_key
JOIN dw.dim_book b          ON b.book_key = f.book_key
JOIN dw.fact_authorship fa  ON fa.book_key = f.book_key
JOIN dw.dim_author a        ON a.author_key = fa.author_key
GROUP BY 1, 2, 3;
COMMENT ON VIEW dp.author_sales_monthly IS 'Copies sold per author and month. A co-written book counts for every co-author.';
