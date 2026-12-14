# Tutorial – answers to the exercises

Check your result here after you have tried the exercise yourself
([back to the tutorial](TUTORIAL.md)). Numbers come from the data in this repository; if you changed
the data (e.g. in Lesson 4), they may differ.

## Lesson 1 – A domain owns its data

`dp.sales_lines` shows a `seller_id`, e.g. the first lines of bill `1/11/2011` were sold by seller
`467`. The real seller identifier is a PIN – personal data. It stays in the internal table; the view
shows a pseudonym from the table `public.seller_pseudonym`, numbered in `md5(pin)` order, so the
number reveals nothing about the person. Consumers can still count sales per seller, but they cannot
tell who the seller is.

## Lesson 2 – Interfaces: SQL and REST

- http://localhost:8000/reviews?isbn=972-13-4684-165-0&min_rating=4 returns **4 reviews**
  (three with rating 4, one with rating 5). In the API docs (`/docs`) type the same values into the
  fields `isbn` and `min_rating`.
- A book with low stock: http://localhost:3002/stock_levels?stock_status=eq.low&limit=1 – for example
  `83-28-1590-9153-4` with 3 copies.

## Lesson 3 – A data product is code

`validate` stops with:

```text
Validation FAILED for 1 product folder(s):
  - inventory/products/stock_levels: productID 'inventory.dp.wrong_name' differs from contract id 'inventory.dp.stock_levels'
```

The description and the contract must name the same product. The check runs before any data is
read, so a broken folder is found at once.

## Lesson 4 – The quality gate

The rule that fails is *"Stock is never negative."* in the contract
(`SELECT count(*) FROM dp.stock_levels WHERE quantity_in_stock < 0` must be `0`). Only
`stock_levels` keeps its last good copy; the other products are refreshed as usual. After the repair
(value 12) and one more run, all products show `passed` and `fresh` again.

## Lesson 5 – Integration and governance

The line is:

```text
Copied sellers.file.salespeople -> sellers.salespeople (restricted, not copied: PIN, DateOfBirth)
```

These two columns are marked `restricted` in the contract of `salespeople`, so the platform does not
copy them to the shared analytics layer.

## Lesson 6 – A consumer-aligned product

| title | copies_sold | quantity_in_stock |
|---|---:|---:|
| The Words's Academy | 185 | 0 |
| The Twins of the Sliver | 178 | 0 |
| The Only Emerald | 171 | 0 |
| Silvery Beginning | 163 | 0 |
| The Thief's Children | 161 | 0 |

The stock levels were generated for this project, so the result shows how the join works, not a real
business problem.

## Lesson 7 – Consumers

After saving `index.md` the home page of Evidence reloads by itself and the table and the bar chart show the 5 titles
with the highest revenue instead of 10. No restart is needed: Evidence rebuilds the page from the Markdown file.

## Lesson 8 – The Sales data warehouse

```sql
SELECT working_day,
       round(sum(revenue)::numeric, 2)                              AS revenue,
       count(DISTINCT sale_date)                                    AS days,
       round((sum(revenue) / count(DISTINCT sale_date))::numeric, 2) AS revenue_per_day
FROM dp.book_sales
GROUP BY 1;
```

| working_day | revenue | days | revenue_per_day |
|---|---:|---:|---:|
| day off | 12 107 968.71 | 1 515 | 7 992.06 |
| working day | 27 055 389.99 | 3 496 | 7 738.96 |

Working days bring more revenue in total only because there are more of them; per day, days off
bring slightly more.

## Lesson 9 – Add your own data product

There is no single answer: the product is ready when `validate` reports no errors, the chain ends
with every job `Exited (0)`, and the new product appears on the *Data products* page, in the catalogue
and in the REST API. The guide in
[`templates/data-product/README.md`](../templates/data-product/README.md) lists what to check in its
step 7.
