-- Aggregated here so the dashboard does not load every single sale.
SELECT year,
       working_day,
       vacation,
       before_holiday_day IS NOT NULL AS before_holiday,
       count(DISTINCT bill_number)    AS bills,
       sum(copies)                    AS copies_sold,
       sum(revenue)                   AS revenue
FROM dp.book_sales
GROUP BY 1, 2, 3, 4
