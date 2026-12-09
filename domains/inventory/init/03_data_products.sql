-- =====================================================================
-- Domain: INVENTORY | Data products (schema "dp")
-- ---------------------------------------------------------------------
-- Descriptions of the products and their columns are NOT written here. They live
-- in the data contracts (domains/inventory/products/*/datacontract.odcs.yaml);
-- the contract_descriptions job copies them into the database (COMMENT ON),
-- so there is only one source of descriptions.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS dp;
COMMENT ON SCHEMA dp IS 'Data products of the Inventory domain (public interface).';

-- stock_status: 0 copies = out_of_stock, 1-4 = low, 5+ = ok
CREATE VIEW dp.stock_levels AS
SELECT isbn,
       quantity_in_stock,
       CASE WHEN quantity_in_stock = 0 THEN 'out_of_stock'
            WHEN quantity_in_stock < 5 THEN 'low'
            ELSE 'ok' END AS stock_status
FROM public.stock_levels;

COMMENT ON TABLE public.stock_levels IS 'Operational inventory system: stock levels.';
