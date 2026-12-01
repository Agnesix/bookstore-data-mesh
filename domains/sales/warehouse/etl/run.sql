-- =====================================================================
-- Domain: SALES | Data warehouse ETL - list of steps
-- ---------------------------------------------------------------------
-- Run by the sales_dw_etl job with psql --single-transaction: either all
-- steps succeed, or nothing changes and the previous data stays.
-- \ir includes a file relative to this one.
-- =====================================================================

-- Lock the published view first. The load locks the dw tables and at the
-- end recreates dp.book_sales; a consumer query takes the view first and then
-- the dw tables. Without this lock the two can wait for each other (deadlock)
-- and Postgres aborts the load. With it, consumers simply wait a few seconds.
DO $$
BEGIN
    IF to_regclass('dp.book_sales') IS NOT NULL THEN
        LOCK TABLE dp.book_sales IN ACCESS EXCLUSIVE MODE;
    END IF;
END $$;

\ir 00_staging.sql
\ir 01_clear.sql
\ir 02_generated_dimensions.sql
\ir 03_source_dimensions.sql
\ir 04_facts.sql
\ir 05_data_products.sql
