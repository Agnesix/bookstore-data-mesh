---
title: Business questions
---

The questions below come from the Bookstore data warehouse case. Each one is answered by a
**consumer** with plain SQL on data products that the domains already publish – nothing had to be
built in the domains for this page. Questions about the Sales domain use the warehouse product
`dp.book_sales`; cross-domain questions use `book_analytics.book_overview` (Sales + Inventory +
Reviews) and the HR attributes of sellers that the warehouse takes from the Sellers domain.

```sql periods
select current_month, previous_month, year_start
from sales_dw.reference_month
```

The data ends in the middle of a month, so the **current month** is the last full month in the data (<Value data={periods} column=current_month fmt="mmmm yyyy"/>) and the **last year** is the 12 full months from <Value data={periods} column=year_start fmt="mmmm yyyy"/> to <Value data={periods} column=current_month fmt="mmmm yyyy"/>.

## Sales: profit over time

### Profit of the current month compared with the previous month

```sql month_vs_previous
select case when m.month = p.current_month then '2 current month' else '1 previous month' end as period,
       m.profit
from sales_dw.sales_monthly_profit m, sales_dw.reference_month p
where m.month in (p.current_month, p.previous_month)
order by period
```

<BarChart data={month_vs_previous} x=period y=profit title="Profit: previous vs current month"/>

### Total and average monthly profit for the last year

```sql last_year
select sum(m.profit) as total_profit,
       avg(m.profit) as avg_monthly_profit
from sales_dw.sales_monthly_profit m, sales_dw.reference_month p
where m.month between p.year_start and p.current_month
```

<BigValue data={last_year} value=total_profit title="Total profit, last year"/>
<BigValue data={last_year} value=avg_monthly_profit title="Average monthly profit, last year"/>

### Profit of the current month compared with the average of the last year

```sql month_vs_year
select m.profit                                  as current_month_profit,
       y.avg_monthly_profit,
       m.profit / y.avg_monthly_profit - 1       as difference_pct
from sales_dw.sales_monthly_profit m,
     sales_dw.reference_month p,
     ${last_year} y
where m.month = p.current_month
```

<BigValue data={month_vs_year} value=current_month_profit title="Current month"/>
<BigValue data={month_vs_year} value=avg_monthly_profit title="Average month, last year"/>
<BigValue data={month_vs_year} value=difference_pct title="Difference"/>

### Profit from sales on public holidays

```sql holidays
select case when is_holiday then 'public holiday' else 'other days' end as day_type,
       sum(bills)  as bills,
       sum(profit) as profit,
       sum(profit) / sum(bills) as profit_per_bill
from sales_dw.sales_by_day_type
group by 1
order by 1 desc
```

<DataTable data={holidays}>
    <Column id=day_type/>
    <Column id=bills fmt=num0/>
    <Column id=profit/>
    <Column id=profit_per_bill/>
</DataTable>

## Sales: what sells

### Copies sold by genre

```sql genres
select genre, copies_sold
from sales_dw.sales_by_genre
order by copies_sold desc
```

<BarChart data={genres} x=genre y=copies_sold swapXY=true title="Copies sold per genre"/>

### Best-selling titles in the current month

```sql top_titles_month
select t.title, t.copies_sold
from sales_dw.sales_by_title_month t, sales_dw.reference_month p
where t.month = p.current_month
order by t.copies_sold desc, t.title
limit 10
```

<DataTable data={top_titles_month}/>

### Most popular authors in the current month

```sql top_authors_month
select a.author, a.copies_sold
from sales_dw.sales_by_author_month a, sales_dw.reference_month p
where a.month = p.current_month
order by a.copies_sold desc, a.author
limit 10
```

<DataTable data={top_authors_month}/>

## Sales: sellers and bookstores

### Sellers by number of books sold (top 10)

```sql sellers_copies
select seller, bookstore, sum(copies_sold) as copies_sold
from sales_dw.sales_by_seller
group by seller_id, seller, bookstore
order by copies_sold desc
limit 10
```

<DataTable data={sellers_copies}/>

### How many of the 10 best-selling titles each seller sold (top 10 sellers)

```sql sellers_top_titles
select seller, bookstore, top_titles_sold, top_title_copies
from sales_dw.sales_by_seller_top_titles
order by top_title_copies desc, top_titles_sold desc
limit 10
```

<DataTable data={sellers_top_titles}/>

### Profit of individual bookstores (top 10)

```sql bookstores_profit
select bookstore, city, profit
from sales_dw.sales_by_bookstore
order by profit desc
limit 10
```

<DataTable data={bookstores_profit}/>

## Cross-domain questions

### Sales and Inventory: are the best-selling titles in stock?

Best-selling titles whose stock is low or zero – sales the bookstore may be losing.

```sql bestsellers_low_stock
select title, copies_sold, quantity_in_stock, stock_status
from book_analytics.book_overview
where stock_status in ('low', 'out_of_stock')
order by copies_sold desc
limit 10
```

<DataTable data={bestsellers_low_stock}/>

### Sales and Reviews: do well-rated books sell better?

```sql rating_bands
select case when avg_rating is null then '0 no reviews'
            when avg_rating < 2 then '1 below 2'
            when avg_rating < 3 then '2 from 2 to 3'
            when avg_rating < 4 then '3 from 3 to 4'
            else '4 from 4 to 5' end as rating,
       count(*)         as books,
       avg(copies_sold) as avg_copies_sold
from book_analytics.book_overview
group by 1
order by 1
```

<BarChart data={rating_bands} x=rating y=avg_copies_sold title="Average copies sold by average rating"/>

Well-rated titles (average 4.5 or more, at least 3 reviews) that sell the least:

```sql good_but_slow
select title, avg_rating, review_count, copies_sold
from book_analytics.book_overview
where avg_rating >= 4.5 and review_count >= 3
order by copies_sold, title
limit 10
```

<DataTable data={good_but_slow}/>

_Stock levels and reviews are synthetic demo data, so these two answers show how the question is
answered, not real business findings._

### Sales and Sellers (HR): do sales depend on the seller's education or experience?

```sql by_education
select seller_education, sum(sellers) as sellers, sum(profit) / sum(sellers) as profit_per_seller
from sales_dw.sales_by_seller_profile
where seller_position = 'seller'
group by 1
order by profit_per_seller desc
```

<DataTable data={by_education}>
    <Column id=seller_education/>
    <Column id=sellers fmt=num0/>
    <Column id=profit_per_seller/>
</DataTable>

```sql by_experience
select seller_work_experience, sum(sellers) as sellers, sum(profit) / sum(sellers) as profit_per_seller
from sales_dw.sales_by_seller_profile
where seller_position = 'seller'
group by 1
order by 1
```

<DataTable data={by_experience}>
    <Column id=seller_work_experience/>
    <Column id=sellers fmt=num0/>
    <Column id=profit_per_seller/>
</DataTable>
