-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 5: data products (schema dp)
-- ---------------------------------------------------------------------
-- The public interface of the warehouse. Consumers (analyst_ro) see only
-- these views, never the star schema (dw) or staging. The seller's PIN is
-- not published: analytics does not need it (sensitive personal data).
--
-- One data product only: the wide table book_sales. Aggregates (per seller,
-- bookstore, author, month ...) are computed by consumers with GROUP BY,
-- so the warehouse does not publish (and maintain) one view per question.
--
-- Views are recreated on every run; read access for analyst_ro / web_anon
-- comes from ALTER DEFAULT PRIVILEGES in platform/postgres/99_roles.sh.
-- =====================================================================

-- Former aggregate products (removed Nov 2026) are dropped first: they
-- depend on book_sales, and existing databases should lose them.
DROP VIEW IF EXISTS dp.author_sales_monthly, dp.bookstore_sales_monthly,
                    dp.seller_sales_monthly;
DROP VIEW IF EXISTS dp.book_sales;

-- ---------------------------------------------------------------------
-- One wide table: every sale with all dimensions spelled out
-- ---------------------------------------------------------------------
CREATE VIEW dp.book_sales AS
WITH book_authors AS (
    SELECT fa.book_key,
           string_agg(a.name_and_surname, ', ' ORDER BY a.name_and_surname) AS authors
    FROM dw.fact_authorship fa
    JOIN dw.dim_author a ON a.author_key = fa.author_key
    GROUP BY fa.book_key
)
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
       ba.authors,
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
LEFT JOIN book_authors ba     ON ba.book_key = f.book_key
LEFT JOIN dw.dim_seller s     ON s.seller_key = f.seller_key
LEFT JOIN dw.dim_bookstore st ON st.bookstore_key = s.bookstore_key;
COMMENT ON VIEW dp.book_sales IS 'Every book sale (bill line) with date, time, book, seller, bookstore and payment attributes. Full history of the Sales domain.';
COMMENT ON COLUMN dp.book_sales.price_category IS 'occasion (< 20), cheap (< 50), typical (< 90), expensive (< 150), absurd (>= 150).';
COMMENT ON COLUMN dp.book_sales.revenue IS 'Paid by the customer: unit price x copies.';
COMMENT ON COLUMN dp.book_sales.purchase_price IS 'Paid to the publisher: revenue / 1.07.';
COMMENT ON COLUMN dp.book_sales.profit IS 'Bookstore margin (7%): revenue - purchase_price.';
COMMENT ON COLUMN dp.book_sales.before_holiday_day IS 'Filled on the day before a holiday, e.g. "tomorrow is Christmas".';
COMMENT ON COLUMN dp.book_sales.seller_id IS 'Warehouse identifier of the seller (the personal identification number is not published).';
COMMENT ON COLUMN dp.book_sales.authors IS 'Authors of the book, separated by commas (a co-written book lists all co-authors).';
