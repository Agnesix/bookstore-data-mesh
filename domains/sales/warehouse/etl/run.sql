-- =====================================================================
-- Domain: SALES | Data warehouse ETL - list of steps
-- ---------------------------------------------------------------------
-- Run by the sales_dw_etl job with psql --single-transaction: either all
-- steps succeed, or nothing changes and the previous data stays.
-- \ir includes a file relative to this one.
-- =====================================================================

\ir 00_staging.sql
\ir 01_clear.sql
\ir 02_generated_dimensions.sql
\ir 03_source_dimensions.sql
\ir 04_facts.sql
\ir 05_data_products.sql
