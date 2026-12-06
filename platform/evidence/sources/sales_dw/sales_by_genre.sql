-- Aggregated here so the dashboard does not load every single sale.
SELECT genre,
       sum(copies) AS copies_sold,
       sum(profit) AS profit
FROM dp.book_sales
GROUP BY 1
