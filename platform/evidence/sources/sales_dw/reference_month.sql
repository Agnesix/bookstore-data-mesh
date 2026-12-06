-- One row: the periods used by the business questions page.
-- The data ends in the middle of a month, so the "current month" is the last FULL month
-- in the data and the "last year" is the 12 full months that end with it.
WITH last_sale AS (
    SELECT date_trunc('month', max(sale_date)) AS last_month FROM dp.book_sales
)
SELECT (last_month - interval '1 month')::date   AS current_month,
       (last_month - interval '2 months')::date  AS previous_month,
       (last_month - interval '12 months')::date AS year_start
FROM last_sale
