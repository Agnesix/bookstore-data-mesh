-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 0: staging
-- ---------------------------------------------------------------------
-- Makes all source data visible inside sales_dw, in schema "staging":
--   * the Sales operational system (sales_db, schema public) through
--     postgres_fdw - foreign tables that read sales_db on every query,
--   * CSV files: products of the Sellers (HR) domain and the warehouse's
--     own reference data (postal codes, holidays, school breaks).
-- The schema is dropped and rebuilt on every run.
--
-- psql variables (set by the sales_dw_etl job): sales_user, sales_pw.
-- \copy is a psql command, not SQL: one line, no semicolon at the end.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Connection to the Sales operational system
-- ---------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS postgres_fdw;

DROP SERVER IF EXISTS sales_src CASCADE;   -- also drops the user mapping and foreign tables
CREATE SERVER sales_src
    FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'sales_db', port '5432', dbname 'sales');

CREATE USER MAPPING FOR CURRENT_USER
    SERVER sales_src
    OPTIONS (user :'sales_user', password :'sales_pw');

DROP SCHEMA IF EXISTS staging CASCADE;
CREATE SCHEMA staging;
COMMENT ON SCHEMA staging IS 'ETL staging area: source data of the Sales data warehouse (rebuilt on every run).';

-- book, author, authorship, bookstore, salesperson, bill, booksale
IMPORT FOREIGN SCHEMA public FROM SERVER sales_src INTO staging;

-- ---------------------------------------------------------------------
-- Sellers (HR) domain products
-- ---------------------------------------------------------------------
CREATE TABLE staging.employees (
    pin              varchar(11),
    name             varchar(15),
    surname          varchar(30),
    bookstore_id     integer,
    date_of_birth    date,
    education        varchar(20),
    position         varchar(20),
    employment_date  date,
    termination_date date
);
\copy staging.employees FROM '/sources/sellers/salespeople.csv' WITH (FORMAT csv, HEADER true)

CREATE TABLE staging.bookstores (
    bookstore_id integer,
    name         varchar(25),
    street       varchar(100),
    postal_code  varchar(6),
    city         varchar(20)
);
\copy staging.bookstores FROM '/sources/sellers/bookstores.csv' WITH (FORMAT csv, HEADER true)

-- ---------------------------------------------------------------------
-- Reference data of the warehouse
-- ---------------------------------------------------------------------
CREATE TABLE staging.postal_codes (
    postal_code varchar(6),
    city        varchar(40),
    province    varchar(20)
);
\copy staging.postal_codes FROM '/reference/postal_codes.csv' WITH (FORMAT csv, HEADER true)

-- One date can have more than one holiday (e.g. Good Friday and April Fool's Day).
CREATE TABLE staging.holidays (
    holiday_date date,
    holiday      varchar(50),
    bank_holiday boolean
);
\copy staging.holidays FROM '/reference/holidays.csv' WITH (FORMAT csv, HEADER true)

CREATE TABLE staging.school_breaks (
    start_date date,
    end_date   date,
    break_type varchar(20)
);
\copy staging.school_breaks FROM '/reference/school_breaks.csv' WITH (FORMAT csv, HEADER true)
