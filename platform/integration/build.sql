-- =====================================================================
-- Platform: integration layer (DuckDB)
-- ---------------------------------------------------------------------
-- Builds analytics.duckdb from the PUBLISHED data products of all
-- domains. Executed by run.py on every run of the "integration" job.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Domain: SELLERS (CSV file)
-- ---------------------------------------------------------------------
CREATE SCHEMA sellers;

CREATE TABLE sellers.salespeople AS
SELECT PIN     AS pin,
       Name    AS name,
       Surname AS surname
FROM read_csv(
    '/sources/sellers/salespeople.csv',
    header = true,
    types  = {'PIN': 'VARCHAR'}
);

COMMENT ON TABLE sellers.salespeople IS 'Salespeople of the bookstore (copy of the Sellers domain CSV file).';

-- ---------------------------------------------------------------------
-- Domain: SALES (PostgreSQL, schema dp) - copied 1:1
-- ---------------------------------------------------------------------
ATTACH '' AS sales_src (TYPE postgres, SECRET sales_pg, READ_ONLY);

CREATE SCHEMA sales;

CREATE TABLE sales.books AS SELECT * FROM sales_src.dp.books;
CREATE TABLE sales.sales_lines AS SELECT * FROM sales_src.dp.sales_lines;
CREATE TABLE sales.sales_by_book AS SELECT * FROM sales_src.dp.sales_by_book;
CREATE TABLE sales.sales_monthly AS SELECT * FROM sales_src.dp.sales_monthly;

DETACH sales_src;

-- ---------------------------------------------------------------------
-- Domain: SALES - data warehouse (PostgreSQL sales_dw, schema dp) - copied 1:1
-- ---------------------------------------------------------------------
ATTACH '' AS sales_dw_src (TYPE postgres, SECRET sales_dw_pg, READ_ONLY);

CREATE SCHEMA sales_dw;

CREATE TABLE sales_dw.book_sales AS SELECT * FROM sales_dw_src.dp.book_sales;
CREATE TABLE sales_dw.seller_sales_monthly AS SELECT * FROM sales_dw_src.dp.seller_sales_monthly;
CREATE TABLE sales_dw.bookstore_sales_monthly AS SELECT * FROM sales_dw_src.dp.bookstore_sales_monthly;
CREATE TABLE sales_dw.author_sales_monthly AS SELECT * FROM sales_dw_src.dp.author_sales_monthly;

DETACH sales_dw_src;

-- ---------------------------------------------------------------------
-- Domain: INVENTORY (PostgreSQL, schema dp) - copied 1:1
-- ---------------------------------------------------------------------
ATTACH '' AS inventory_src (TYPE postgres, SECRET inventory_pg, READ_ONLY);

CREATE SCHEMA inventory;

CREATE TABLE inventory.stock_levels AS SELECT * FROM inventory_src.dp.stock_levels;

DETACH inventory_src;

-- ---------------------------------------------------------------------
-- Domain: REVIEWS (REST API of the FastAPI microservice) - copied 1:1
-- ---------------------------------------------------------------------
SET force_download = true;

CREATE SCHEMA reviews;

CREATE TABLE reviews.reviews AS SELECT * REPLACE (CAST(created_at AS TIMESTAMP)::DATE AS created_at)
FROM read_json('http://reviews_api:8000/reviews');

CREATE TABLE reviews.ratings AS SELECT *
FROM read_json('http://reviews_api:8000/ratings');
