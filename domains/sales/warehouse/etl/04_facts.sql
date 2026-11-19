-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 4: fact tables
-- =====================================================================

-- ---------------------------------------------------------------------
-- fact_book_sale: one row per bill line
-- (purchase_price and profit are generated columns computed from revenue)
-- ---------------------------------------------------------------------
INSERT INTO dw.fact_book_sale (transaction_no, book_key, sale_date_key, payment_date_key, time_key,
                               seller_key, junk_key, amount, revenue)
SELECT sl.bill_number,
       b.book_key,
       sd.date_key,
       pd.date_key,
       t.time_key,
       s.seller_key,
       j.junk_key,
       sl.copies,
       sl.price * sl.copies
FROM staging.sale_lines sl
JOIN dw.dim_book b       ON b.isbn = sl.isbn AND b.price_category = sl.price_category
JOIN dw.dim_date sd      ON sd.calendar_date = sl.issuedate::date
JOIN dw.dim_date pd      ON pd.calendar_date = sl.paymentdate::date
JOIN dw.dim_time t       ON t.hour = extract(hour FROM sl.issuedate)
JOIN dw.dim_junk j       ON j.position = sl.place AND j.type_of_payment = sl.payment
LEFT JOIN dw.dim_seller s ON s.pin = sl.pin AND s.is_current;

-- ---------------------------------------------------------------------
-- fact_authorship: every book version (title + price category) x author
-- ---------------------------------------------------------------------
INSERT INTO dw.fact_authorship (author_key, book_key)
SELECT a.author_key, b.book_key
FROM staging.authorship au
JOIN dw.dim_author a ON a.author_id = au.fk_author
JOIN dw.dim_book b   ON b.isbn = au.fk_book;

-- ---------------------------------------------------------------------
-- Check: the warehouse must match the Sales operational system exactly.
-- A mismatch aborts the whole ETL (and rolls it back).
-- ---------------------------------------------------------------------
DO $$
DECLARE
    src_lines bigint; src_revenue numeric;
    dw_lines  bigint; dw_revenue  numeric;
BEGIN
    SELECT count(*), sum(price * numberofcopies) INTO src_lines, src_revenue FROM staging.booksale;
    SELECT count(*), sum(revenue)                INTO dw_lines,  dw_revenue  FROM dw.fact_book_sale;
    IF src_lines <> dw_lines OR src_revenue <> dw_revenue THEN
        RAISE EXCEPTION 'Warehouse does not match the source: % lines / % revenue vs % / %',
            dw_lines, dw_revenue, src_lines, src_revenue;
    END IF;
    RAISE NOTICE 'Check passed: % sale lines, revenue %', dw_lines, dw_revenue;
END $$;
