-- Aggregated here so the dashboard does not load every single sale.
-- "authors" lists all co-authors, so a co-written book counts for each of them.
SELECT author,
       sum(copies) AS copies_sold
FROM dp.book_sales,
     unnest(string_to_array(authors, ', ')) AS author
GROUP BY 1
