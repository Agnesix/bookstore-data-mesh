-- Copies sold per author and month; "authors" is a ", "-separated list, so one sale
-- counts for every author of the book.
SELECT date_trunc('month', sale_date)::date AS month,
       author,
       sum(copies)                          AS copies_sold
FROM dp.book_sales,
     unnest(string_to_array(authors, ', ')) AS author
GROUP BY 1, 2
