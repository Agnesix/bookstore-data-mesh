---
title: Inventory
---

The **Inventory** domain is responsible for the stock: how many copies of each
book are in stock and whether the stock level is sufficient.

| | |
|---|---|
| **Owner** | Inventory team |
| **System** | Stock database `inventory_db` |
| **Technology** | PostgreSQL |
| **Data products** | <Value data={domain_products_list} column=products/> |
| **Interfaces** | SQL – `localhost:5434`, database `inventory`, schema `dp` (role `analyst_ro`) · REST – [localhost:3002](http://localhost:3002/stock_levels) |
| **Uses data of** | – (this page adds book titles from Sales `dp.books`) |

_Data on this page is read directly from the Inventory stock database (PostgreSQL, schema `dp`)._

The stock status is defined by the Inventory domain itself:
**out_of_stock** = 0 copies, **low** = 1–4 copies, **ok** = 5 or more.

## Key figures

```sql totals
select sum(quantity_in_stock)                          as copies_in_stock,
       count(*) filter (where stock_status = 'low')          as low_stock,
       count(*) filter (where stock_status = 'out_of_stock') as out_of_stock
from inventory.stock_levels
```

<BigValue data={totals} value=copies_in_stock title="Copies in stock" fmt=num0/>
<BigValue data={totals} value=low_stock       title="Titles with low stock"/>
<BigValue data={totals} value=out_of_stock    title="Titles out of stock"/>

## Titles by stock status

```sql by_status
select stock_status, count(*) as titles
from inventory.stock_levels
group by stock_status
order by titles desc
```

<BarChart data={by_status} x=stock_status y=titles title="Number of titles per stock status"/>

## Books to reorder

```sql to_reorder
select s.isbn, b.title, s.quantity_in_stock, s.stock_status
from inventory.stock_levels s
left join sales.books b using (isbn)
where s.stock_status <> 'ok'
order by s.quantity_in_stock, b.title
```

<DataTable data={to_reorder}/>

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
where domain = 'inventory'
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
