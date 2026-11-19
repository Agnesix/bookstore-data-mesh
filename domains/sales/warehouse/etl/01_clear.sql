-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 1: clear the star schema
-- ---------------------------------------------------------------------
-- Every run rebuilds the warehouse from scratch (one full load).
-- The whole ETL runs in one transaction, so if a later step fails this
-- TRUNCATE is rolled back too and the previous data stays.
-- =====================================================================

TRUNCATE dw.fact_book_sale, dw.fact_authorship,
         dw.dim_seller, dw.dim_bookstore, dw.dim_author, dw.dim_book,
         dw.dim_junk, dw.dim_time, dw.dim_date
RESTART IDENTITY;
