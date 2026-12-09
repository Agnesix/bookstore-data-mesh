-- =====================================================================
-- Domain: BOOK ANALYTICS | Data product: book_overview
-- ---------------------------------------------------------------------
-- Consumer-aligned data product: one row per book, combining
-- Sales (sales, revenue), Inventory (stock) and Reviews (ratings).
-- Joined by "isbn". Owner: Book Analytics domain.
-- Runs in the platform's DuckDB engine, after the platform has
-- copied all source data products (from their data contracts, run.py).
-- =====================================================================

CREATE SCHEMA book_analytics;

-- LEFT JOINs from sales.books: every book stays, even without sales, stock or reviews
CREATE TABLE book_analytics.book_overview AS
SELECT b.isbn,
       b.title,
       b.genre,
       b.authors,
       coalesce(s.copies_sold, 0) AS copies_sold,
       coalesce(s.revenue, 0)     AS revenue,
       i.quantity_in_stock,
       i.stock_status,
       coalesce(r.review_count, 0) AS review_count,
       r.avg_rating
FROM sales.books b
         LEFT JOIN sales.sales_by_book  s USING (isbn)
         LEFT JOIN inventory.stock_levels i USING (isbn)
         LEFT JOIN reviews.ratings       r USING (isbn);

COMMENT ON TABLE book_analytics.book_overview IS
  'One row per book: sales, stock level and reader ratings combined from three domains by ISBN.';
