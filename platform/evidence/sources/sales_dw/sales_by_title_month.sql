-- Copies sold per title and month (the page picks the month).
SELECT date_trunc('month', sale_date)::date AS month,
       isbn,
       title,
       sum(copies)                          AS copies_sold
FROM dp.book_sales
GROUP BY 1, 2, 3
