-- Aggregated here so the dashboard does not load every single sale.
SELECT bookstore,
       city,
       province,
       count(DISTINCT bill_number) AS bills,
       sum(copies)                 AS copies_sold,
       sum(revenue)                AS revenue,
       sum(profit)                 AS profit
FROM dp.book_sales
GROUP BY 1, 2, 3
