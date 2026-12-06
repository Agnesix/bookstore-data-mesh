-- Aggregated here so the dashboard does not load every single sale.
SELECT year,
       working_day,
       vacation,
       holiday IS NOT NULL            AS is_holiday,
       before_holiday_day IS NOT NULL AS before_holiday,
       count(DISTINCT bill_number)    AS bills,
       sum(copies)                    AS copies_sold,
       sum(revenue)                   AS revenue,
       sum(profit)                    AS profit
FROM dp.book_sales
GROUP BY 1, 2, 3, 4, 5
