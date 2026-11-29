-- Aggregated here so the dashboard does not load every single sale.
SELECT seller_id,
       seller,
       seller_position,
       bookstore,
       sum(copies) AS copies_sold,
       sum(profit) AS profit
FROM dp.book_sales
GROUP BY 1, 2, 3, 4
