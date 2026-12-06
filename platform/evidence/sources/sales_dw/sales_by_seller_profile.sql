-- Sales by seller attributes that come from the Sellers (HR) domain.
SELECT seller_position,
       seller_education,
       seller_work_experience,
       count(DISTINCT seller_id) AS sellers,
       sum(copies)               AS copies_sold,
       sum(profit)               AS profit
FROM dp.book_sales
GROUP BY 1, 2, 3
