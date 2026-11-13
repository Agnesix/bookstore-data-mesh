# Bookstore Data Mesh

```sql top_books
select title, copies_sold, revenue, avg_rating
from analytics.book_overview
order by revenue desc
limit 10
```

<DataTable data={top_books}/>
