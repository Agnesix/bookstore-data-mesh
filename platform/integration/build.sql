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
