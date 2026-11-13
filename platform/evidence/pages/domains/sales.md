---
title: Sales
---

The **Sales** domain owns the bookstore's operational sales system:
books, bills, bookstores and salespeople.

| | |
|---|---|
| **Owner** | Sales team |
| **Technology** | PostgreSQL |
| **Data products** | `dp.books`, `dp.sales_lines`, `dp.sales_by_book`, `dp.sales_monthly` |
| **Interfaces** | SQL – `localhost:5433`, schema `dp` (role `analyst_ro`) · REST – [localhost:3001](http://localhost:3001/sales_by_book) |

_Data on this page is read directly from the Sales domain (PostgreSQL, schema `dp`)._

## Key figures

```sql totals
select sum(revenue)     as total_revenue,
       sum(copies_sold) as total_copies,
       count(*)         as titles_sold
from sales.sales_by_book
```

<BigValue data={totals} value=total_revenue title="Total revenue"/>
<BigValue data={totals} value=total_copies  title="Copies sold"/>
<BigValue data={totals} value=titles_sold   title="Titles sold"/>

## Sales by month

```sql monthly
select month, revenue, copies_sold
from sales.sales_monthly
order by month
```

<BarChart data={monthly} x=month y=revenue title="Revenue by month"/>

## Best-selling books

```sql top_books
select title, genre, copies_sold, revenue
from sales.sales_by_book
order by revenue desc
limit 5
```

<DataTable data={top_books}/>
