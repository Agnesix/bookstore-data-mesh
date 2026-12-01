---
title: Reviews
---

The **Reviews** domain is responsible for reader reviews: a rating from 1 to 5,
a short text, tags and replies from the bookstore. A review is a natural JSON document,
so the domain stores it in a document database.

| | |
|---|---|
| **Owner** | Reviews team |
| **System** | Reviews microservice `reviews_api` with database `reviews_db` |
| **Technology** | MongoDB + FastAPI |
| **Data products** | <Value data={domain_products_list} column=products/> |
| **Interfaces** | REST – [localhost:8000/docs](http://localhost:8000/docs) |
| **Uses data of** | – (this page adds book titles from Sales `dp.books`) |

_The Reviews domain publishes its data only through a REST API. Evidence cannot read
an API directly, so this page uses the copy made by the platform's integration
layer (DuckDB, schema `reviews`)._

## Key figures

```sql totals
select count(*)                                          as review_count,
       round(avg(rating), 2)                             as avg_rating,
       count(distinct isbn)                              as books_reviewed,
       avg(verified_purchase::int)                       as verified_pct
from reviews.reviews
```

<BigValue data={totals} value=review_count   title="Reviews" fmt=num0/>
<BigValue data={totals} value=avg_rating     title="Average rating"/>
<BigValue data={totals} value=books_reviewed title="Books reviewed"/>
<BigValue data={totals} value=verified_pct   title="Verified purchases"/>

## Rating distribution

```sql distribution
select rating::varchar || ' ★' as rating, count(*) as reviews
from reviews.reviews
group by all
order by rating
```

<BarChart data={distribution} x=rating y=reviews title="Number of reviews per rating"/>

## Best and worst rated books

Only books with at least three reviews, so one or two opinions do not decide the ranking.

```sql best_rated
select b.title, r.avg_rating, r.review_count
from reviews.ratings r
left join sales.books b using (isbn)
where r.review_count >= 3
order by r.avg_rating desc, r.review_count desc
limit 10
```

<DataTable data={best_rated} title="Top 10 best rated"/>

```sql worst_rated
select b.title, r.avg_rating, r.review_count
from reviews.ratings r
left join sales.books b using (isbn)
where r.review_count >= 3
order by r.avg_rating, r.review_count desc
limit 10
```

<DataTable data={worst_rated} title="Top 10 worst rated"/>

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
where domain = 'reviews'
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
