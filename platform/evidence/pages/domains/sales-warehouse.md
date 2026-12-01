---
title: Sales – data warehouse
---

The **Sales** domain is responsible for selling books. It runs two systems:
the **operational database** ([Sales](/domains/sales)) and the **data warehouse** (this page) –
a star schema rebuilt by the `sales_dw_etl` job, which answers questions about sellers,
bookstores, authors and holidays across the full sales history.

| | |
|---|---|
| **Owner** | Sales team |
| **System** | Data warehouse `sales_dw` (internal star schema `dw`) |
| **Technology** | PostgreSQL |
| **Data products** | <Value data={domain_products_list} column=products/> – every sale with all attributes; consumers aggregate it themselves |
| **Interfaces** | SQL – `localhost:5435`, database `sales_dw`, schema `dp` (role `analyst_ro`) |
| **Uses data of** | Sales operational database (bills, books, authors), Sellers (employees, bookstore addresses) |

_Data on this page is read directly from the Sales data warehouse (PostgreSQL, schema `dp`)._

## Key figures

```sql totals
select sum(revenue)     as total_revenue,
       sum(profit)      as total_profit,
       sum(bills)       as total_bills
from sales_dw.sales_by_bookstore
```

<BigValue data={totals} value=total_revenue title="Revenue"/>
<BigValue data={totals} value=total_profit  title="Profit (7% margin)"/>
<BigValue data={totals} value=total_bills   title="Bills" fmt=num0/>

## Profit by province

```sql provinces
select province, sum(profit) as profit, count(distinct bookstore) as bookstores
from sales_dw.sales_by_bookstore
group by province
order by profit desc
```

<BarChart data={provinces} x=province y=profit swapXY=true title="Profit by province"/>

## Top 10 sellers by profit

```sql top_sellers
select seller, bookstore, seller_position, sum(copies_sold) as copies_sold, sum(profit) as profit
from sales_dw.sales_by_seller
group by seller_id, seller, bookstore, seller_position
order by profit desc
limit 10
```

<DataTable data={top_sellers}/>

## Top 10 authors by copies sold

```sql top_authors
select author, sum(copies_sold) as copies_sold
from sales_dw.sales_by_author
group by author
order by copies_sold desc
limit 10
```

<BarChart data={top_authors} x=author y=copies_sold swapXY=true title="Copies sold per author"/>

## Do holidays change sales?

```sql day_types
select case when before_holiday then 'day before a holiday'
            when working_day = 'day off' then 'day off'
            else 'ordinary working day' end as day_type,
       sum(copies_sold) as copies_sold,
       sum(bills)       as bills,
       sum(copies_sold) / sum(bills) as copies_per_bill
from sales_dw.sales_by_day_type
group by 1
order by 1
```

<DataTable data={day_types}/>

```sql vacations
select vacation, sum(copies_sold) as copies_sold
from sales_dw.sales_by_day_type
group by vacation
order by copies_sold desc
```

<BarChart data={vacations} x=vacation y=copies_sold title="Copies sold: school holidays vs the rest of the year"/>

## Data products of this domain

_This list is built automatically from the product folders of the domain (data contract +
product description) – see the page [Data products](/data-products) for all domains._

```sql domain_products
select case split_part(product_id, '.', 2)
            when 'api'       then '/' || split_part(product_id, '.', 3)
            when 'warehouse' then 'dp.' || split_part(product_id, '.', 3)
            else split_part(product_id, '.', 2) || '.' || split_part(product_id, '.', 3)
       end as product,
       name, version, description
from mesh.data_products
where folder like 'sales/warehouse/%'
order by product
```

```sql domain_products_list
select string_agg(product, ', ' order by product) as products
from ${domain_products}
```

<DataTable data={domain_products} rows=all>
    <Column id=product title="Product"/>
    <Column id=name/>
    <Column id=version/>
    <Column id=description wrap=true/>
</DataTable>
