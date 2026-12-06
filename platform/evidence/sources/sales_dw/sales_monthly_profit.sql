-- Aggregated here so the dashboard does not load every single sale.
SELECT date_trunc('month', sale_date)::date AS month,
       count(DISTINCT bill_number)          AS bills,
       sum(copies)                          AS copies_sold,
       sum(profit)                          AS profit
FROM dp.book_sales
GROUP BY 1
