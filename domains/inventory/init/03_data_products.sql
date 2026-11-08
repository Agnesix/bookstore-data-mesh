-- =====================================================================
-- Domain: INVENTORY | Data products (schema "dp")
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS dp;
COMMENT ON SCHEMA dp IS 'Data products of the Inventory domain (public interface).';

CREATE VIEW dp.stock_levels AS
SELECT isbn,
       quantity_in_stock,
       CASE WHEN quantity_in_stock = 0 THEN 'out_of_stock'
            WHEN quantity_in_stock < 5 THEN 'low'
            ELSE 'ok' END AS stock_status
FROM public.stock_levels;
COMMENT ON VIEW dp.stock_levels IS 'Current stock level of each book with a status (out_of_stock / low / ok).';
COMMENT ON COLUMN dp.stock_levels.stock_status IS 'out_of_stock = 0 copies, low = 1-4 copies, ok = 5 or more.';

COMMENT ON TABLE public.stock_levels IS 'Operational inventory system: stock levels.';