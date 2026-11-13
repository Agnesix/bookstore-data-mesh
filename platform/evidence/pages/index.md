# Bookstore Data Mesh

```sql top_books
select title, copies_sold, revenue, avg_rating
from book_analytics.book_overview
order by revenue desc
limit 10
```

<DataTable data={top_books}/>

<BarChart data={top_books} x=title y=revenue swapXY=true title="Revenue per best titles sold"/>
