-- How many copies of the 10 best-selling titles (whole history) each seller sold.
WITH top_titles AS (
    SELECT isbn
    FROM dp.book_sales
    GROUP BY isbn
    ORDER BY sum(copies) DESC, isbn
    LIMIT 10
)
SELECT seller_id,
       seller,
       bookstore,
       count(DISTINCT isbn) AS top_titles_sold,
       sum(copies)          AS top_title_copies
FROM dp.book_sales
WHERE isbn IN (SELECT isbn FROM top_titles)
GROUP BY 1, 2, 3
