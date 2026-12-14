# Tutorial: run and explore the bookstore data mesh

A hands-on walk through the project for a student who has never seen it. You start the whole system
on your own computer, then go through short lessons. Each one shows one data mesh idea, tells you
where the code is, and ends with a small exercise.
Answers to the exercises are in [`TUTORIAL_ANSWERS.md`](TUTORIAL_ANSWERS.md) – try first, then check.

**Time:** about 2 hours (plus 5–10 minutes for the first start).
**You need to know:** basic SQL and how to type commands in a terminal. No Python or Docker
experience needed.

---

## 0. Before you start

| You need | Notes |
|---|---|
| Docker Desktop (with Docker Compose v2) | Windows, macOS or Linux. Give Docker **at least 4 GB of memory** (Settings → Resources). |
| About 15 GB of free disk space | images take ~12 GB, data volumes ~1.5 GB |
| Git | to clone the repository |
| A browser | all user interfaces are web pages |

Commands below are for **PowerShell** (Windows). On macOS / Linux they are the same, except
`Copy-Item` → `cp`.

## 1. Start the system

```powershell
git clone https://github.com/Agnesix/bookstore-data-mesh.git
cd bookstore-data-mesh
Copy-Item .env.example .env
```

Open `.env` in an editor and replace every `change_it` with your own password
(**letters and digits only**: the passwords go into connection URLs). Then:

```powershell
docker compose up -d --build
```

The first start downloads images and builds a few of them. Then check the state:

```powershell
docker compose ps -a
```

Wait until the long-running services are `running` / `healthy` and every one-off job shows
`Exited (0)`: `sales_dw_etl`, `contract_descriptions`, `contract_tests_source`, `integration`,
`contract_tests_consumer`, `integration_publish`, `superset_init`, `catalog_loader`.
Evidence (http://localhost:3000) needs a few more minutes on the first start, because it installs
its npm packages.
Something failed or looks wrong? See [When something goes wrong](#when-something-goes-wrong) at the end of
this tutorial.

**Little disk space or memory?** Start the system in parts instead – see
[README – Start in parts](../README.md#start-in-parts-less-disk-space-or-memory). Step 1 (domains +
data chain) is enough for Lessons 1–6 and 8 (the Evidence pages they mention need step 2); Lesson 7
needs steps 2–4.

> **Exit code** = how a program reports its result: `0` means success, anything else means an error.
> Docker Compose uses it to decide whether the next job may start.

### Docker commands used in this tutorial

You do not need to know Docker for the lessons, but it helps to know what the commands do.
A **service** is one part of the system (a database, an API, a job) described in `docker-compose.yml`;
a **container** is a running copy of it.

| Command | What it does |
|---|---|
| `docker compose up -d --build` | starts every service; `-d` = in the background (you get the terminal back), `--build` = build the project's own images first |
| `docker compose up <service>` | starts one service (and what it depends on) and shows its output; used for the jobs, e.g. `integration_publish` |
| `docker compose ps -a` | lists the containers and their state; `-a` = also the jobs that have already finished |
| `docker compose logs --tail 20 <service>` | shows the output of a service; `--tail 20` = only the last 20 lines (the log keeps every earlier run) |
| `docker compose restart <service>` | restarts one service, e.g. `evidence` |
| `docker compose stop` / `down -v` | stops everything; `down -v` also deletes the containers and the data volumes (a start from zero) |
| `docker exec -it <container> psql -h localhost -U <user> -d <database>` | opens the `psql` SQL client inside a database container: `-it` = interactive (you can type), `-U` = user name, `-d` = database, `-h localhost` = log in over the network, so the password is checked |
| `docker exec <container> psql -U <user> -d <database> -c "<SQL>"` | runs one SQL command and returns; `-c` = the command to run |

## 2. The big picture

A bookstore has several business areas (**domains**). In a data mesh each domain **owns its data**
and publishes part of it as **data products**: datasets with an owner, a description, a stable
interface and a promise about quality (a **data contract**). A shared **platform** gives every
domain the same tools, and common rules (**federated governance**) say for example how personal
data is handled.

```
 DOMAINS (own their data)            PLATFORM (shared jobs)                  CONSUMERS
 Sales          PostgreSQL  ─┐   contract tests (quality gate)
 Sales DW       PostgreSQL  ─┤   integration → analytics.duckdb  ──────▶  Evidence  :3000
 Inventory      PostgreSQL  ─┼─▶ publishing                       ──────▶  Superset  :8088
 Reviews        MongoDB+API ─┤   catalogue                        ──────▶  Amundsen  :5000
 Sellers (HR)   CSV files   ─┤
 Book Analytics SQL         ─┘   every product: domains/<domain>/products/<name>/
```

| Term | In this project |
|---|---|
| Domain | a folder `domains/<domain>/` with its own system and team |
| Data product | a view in schema `dp`, a REST endpoint, a CSV file or a DuckDB table |
| `dp` schema | the only part of a domain database that consumers can read |
| Source-aligned product | data from the domain's own system (most products) |
| Consumer-aligned product | built from other products (`book_overview` in Book Analytics) |
| Data contract | `datacontract.odcs.yaml`: columns, types, descriptions, owner, quality rules |
| Product description | `dataproduct.yaml`: purpose, who may use it, how to reach it |
| `analyst_ro` | the read-only login that every consumer uses |

The **order of the data chain** is set by `depends_on` in [`docker-compose.yml`](../docker-compose.yml):

```
databases ─▶ sales_dw_etl ─▶ contract_descriptions ─▶ contract_tests_source ─▶ integration
          ─▶ contract_tests_consumer ─▶ integration_publish ─▶ (Evidence, Superset read the file)
```

---

## Lesson 1 – A domain owns its data, consumers see only `dp`

Each Postgres domain has internal tables (schema `public`) and a public interface (schema `dp`).
Consumers log in as `analyst_ro`, which may read only `dp`.

Connect to the Sales database as a consumer (it asks for `ANALYST_PASSWORD` from your `.env`):

```powershell
docker exec -it sales_db psql -h localhost -U analyst_ro -d sales
```

Inside `psql` type:

```sql
\dv dp.*                         -- the data products (views)
SELECT * FROM dp.books LIMIT 3;  -- works
SELECT * FROM public.book;       -- ERROR: permission denied
\q
```

**`psql` tips.** Type one command at a time and end every SQL command with `;` – without it `psql`
waits for more input (the prompt changes from `=>` to `->`). A long result opens in a pager: scroll
with the arrows and press `q` to leave it. `\r` clears a half-typed command, `\q` leaves `psql`.


**Where is the code?**
- [`domains/sales/init/02_data_products.sql`](../domains/sales/init/02_data_products.sql) – the views of `dp`.
  They store no data; they are queries over the internal tables, so the domain may change its tables
  as long as the views keep their shape.
- [`platform/postgres/99_roles.sh`](../platform/postgres/99_roles.sh) – the shared roles, the same in every domain.

**Exercise.** Look at `dp.sales_lines`: who sold the book? Why is there a `seller_id` and not the
seller's PIN? (Hint: read the comment above `seller_pseudonym` in `02_data_products.sql`.)

## Lesson 2 – Interfaces: SQL and REST

The same products are available over REST, without writing any code: PostgREST turns every view of
`dp` into an endpoint. Open in the browser:

- http://localhost:3001/books?limit=5
- http://localhost:3001/sales_by_book?order=revenue.desc&limit=5
- http://localhost:3002/stock_levels?stock_status=eq.out_of_stock&limit=5

The Reviews domain stores documents in MongoDB and publishes them through its own small API
(FastAPI). Open http://localhost:8000/docs and try `GET /reviews` and `GET /ratings` with
**Try it out**. For `GET /reviews` fill in `isbn` (e.g. `972-13-4684-165-0`): without a filter it
returns all ~7,500 reviews, which the docs page cannot display.

**Where is the code?**
- PostgREST has no code, only settings: services `sales_api`, `inventory_api` in `docker-compose.yml`.
- Reviews API: [`domains/reviews/service/app/main.py`](../domains/reviews/service/app/main.py) (about 60 lines).

**Exercise.** Find the reviews of book `972-13-4684-165-0` with a rating of at least 4
(parameters `isbn` and `min_rating`). Then find a book with `stock_status` `low` over REST.

## Lesson 3 – A data product is code: contract + description

Open the folder [`domains/inventory/products/stock_levels/`](../domains/inventory/products/stock_levels/).
It has two files, and **this folder is the only registration of the product** – no list of products
exists anywhere else.

- `datacontract.odcs.yaml` ([ODCS](https://bitol-io.github.io/open-data-contract-standard) v3.2.0):
  - `servers` – where the product lives (`docker` = inside the compose network, `local` = from your computer),
  - `schema` → `properties` – columns with types and descriptions,
  - `quality` – rules that are **tested automatically**, e.g. *stock is never negative*,
  - `classification: restricted` (in other products) – personal data.
- `dataproduct.yaml` ([ODPS](https://opendataproducts.org/v4.2/) 4.2): purpose, `visibility`
  (who may use it), access ports, update frequency, licence.

Check the files of all products (no database needed):

```powershell
docker compose run --rm --no-deps contract_tests_source validate
```

**Exercise.** In `dataproduct.yaml` of `stock_levels` change `productID` to a wrong value, run the
command again and read the error. Undo the change:

```powershell
git restore domains/inventory/products/stock_levels/dataproduct.yaml
```

**Where is the code?** [`platform/contracts/run.py`](../platform/contracts/run.py), function `validate_folder`.

## Lesson 4 – The quality gate

Before the data is integrated, `contract_tests_source` tests **every source product against its
contract** (with the tool [datacontract-cli](https://cli.datacontract.com)) and stores the result per
product. The integration job takes fresh data only from products that passed; a product that failed
keeps its **last good copy**. One broken product does not stop the rest.

Run the whole chain and watch the logs:

```powershell
docker compose up --build integration_publish
```

Then open http://localhost:3000/data-products – the section *Quality gate – last run* shows the
status of each product and where its data comes from (`fresh` / `last good copy`).

**Exercise – break a product on purpose.** Log in as the **owner** of the Inventory database (this
is the domain team, not a consumer) and make one stock level negative:

```powershell
docker exec inventory_db psql -U admin -d inventory -c "UPDATE public.stock_levels SET quantity_in_stock = -1 WHERE isbn = '972-13-4684-165-0'"
```

(`admin` is `POSTGRES_USER` from `.env`.) Run the chain again (`docker compose up integration_publish`).
What to look for (the logs keep every earlier run too, so look only at the end – `--tail` shows the last lines):
- `docker compose logs --tail 12 contract_tests_source` lists `FAILED  inventory/products/stock_levels` with the rule that failed,
- `docker compose logs --tail 25 integration` says `KEPT LAST GOOD COPY of inventory.dp.stock_levels`,
- the *Data products* page (after `docker compose restart evidence`) shows the product as failed,
- the REST API http://localhost:3002/stock_levels?isbn=eq.972-13-4684-165-0 still shows `-1`:
  the gate protects the analytics layer, not the domain's own system.

Repair it (the original value is 12) and run the chain once more – everything is green again:

```powershell
docker exec inventory_db psql -U admin -d inventory -c "UPDATE public.stock_levels SET quantity_in_stock = 12 WHERE isbn = '972-13-4684-165-0'"
docker compose up integration_publish
```

**Where is the code?** `platform/contracts/run.py` (functions `test_products`, `write_results`) and
[`platform/integration/run.py`](../platform/integration/run.py) (function `copy_products`).

## Lesson 5 – Integration and governance

The integration job copies every product **1:1** into one DuckDB file, `analytics.duckdb`, but it
**never copies columns marked `restricted`** (personal data). It builds a new file in a "waiting
room" (`analytics.staged.duckdb`); `integration_publish` swaps it in only after the consumer tests.

Look inside the published file with Python (the integration image has DuckDB installed):

```powershell
docker compose run --rm --no-deps integration python
```

```python
import duckdb
con = duckdb.connect("/data/analytics.duckdb", read_only=True)
con.sql("SELECT schema_name, table_name, estimated_size FROM duckdb_tables() ORDER BY 1, 2")
con.sql("DESCRIBE sellers.salespeople")      # no PIN, no DateOfBirth
con.sql("SELECT product_id, owner, contract_status, data_from FROM mesh.data_products")
exit()
```

Compare with the HR file [`domains/sellers/data/salespeople.csv`](../domains/sellers/data/salespeople.csv)
and its contract `domains/sellers/products/salespeople/datacontract.odcs.yaml`: which columns are
`restricted`? The table `mesh.data_products` is the list of all products, made from the contracts
and descriptions; Evidence shows it on the *Data products* page.

**Exercise.** Run `docker compose logs --tail 25 integration` and find the line that says which columns were
not copied.

## Lesson 6 – A consumer-aligned product

The Book Analytics domain needs one row per book with sales, stock and rating. It does not ask the
other teams to build it: it combines their products itself, with its own SQL, run by the platform:
[`domains/book-analytics/duckdb/01_book_overview.sql`](../domains/book-analytics/duckdb/01_book_overview.sql).
Its contract (`domains/book-analytics/products/book_overview/`) has a rule that **no book may get
lost in the joins**; `contract_tests_consumer` checks it in the waiting-room file.

**Exercise.** In the Python session from Lesson 5, find the best-selling books that are out of stock:

```python
con.sql("""
    SELECT title, copies_sold, quantity_in_stock
    FROM book_analytics.book_overview
    WHERE stock_status = 'out_of_stock'
    ORDER BY copies_sold DESC LIMIT 5""")
```

Think about it: if Inventory publishes a new product, does it appear in `book_overview`
automatically? (No – the consumer decides what it uses, by changing its SQL and its contract.)

## Lesson 7 – Consumers: dashboards, self-service and the catalogue

**Evidence** – http://localhost:3000. Dashboards are Markdown files with SQL
([`platform/evidence/pages/`](../platform/evidence/pages/)); the data comes from the sources in
`platform/evidence/sources/` (Sales, Inventory and the warehouse directly from the domains, the rest
from `analytics.duckdb`). Evidence loads the data once when it starts; to reload it run
`docker compose restart evidence`. The page *Business questions* shows what a consumer can answer
using only published products, without asking any domain to build something new.

*Exercise:* open `platform/evidence/pages/index.md`, change `limit 10` to `limit 5`, save, and watch
the home page refresh. Undo with `git restore platform/evidence/pages/index.md`.

**Superset** – http://localhost:8088, login `admin` / `SUPERSET_ADMIN_PASSWORD`. Open the dashboard
*Bookstore overview*, then **SQL → SQL Lab**, choose the database *Analytics (DuckDB)* and query
`book_analytics.book_overview`. Connections to the domains use `analyst_ro`, so here too you cannot
read internal tables. The dashboard is stored as YAML in `platform/superset/dashboards/` and imported
at start-up.

**Amundsen** – http://localhost:5000. Search for `isbn` or `sales`. Every product has its owner,
column descriptions, badges (*source-aligned* / *consumer-aligned*) and how to reach it – all taken
from the product folders by [`platform/catalog/load_catalog.py`](../platform/catalog/load_catalog.py).
The catalogue does not connect to the databases: it shows what the contracts promise.

## Lesson 8 – One domain, two systems: the Sales data warehouse

The Sales domain also runs a data warehouse (`sales_dw`): a **star schema** (fact table of sales +
dimensions date, time, book, author, seller, bookstore) in the internal schema `dw`, and one wide
product `dp.book_sales`.

The ETL [`domains/sales/warehouse/etl/run.sql`](../domains/sales/warehouse/etl/run.sql) runs steps
00–05 in **one transaction**: it reads the Sales database through `postgres_fdw` and the HR CSV files,
rebuilds the star schema and finally checks that the warehouse matches the source exactly. If anything
fails, nothing changes.

```powershell
docker compose logs sales_dw_etl          # look for "Check passed: 54671 sale lines ..."
docker exec -it sales_dw psql -h localhost -U analyst_ro -d sales_dw
```

```sql
SELECT province, sum(revenue) AS revenue
FROM dp.book_sales GROUP BY 1 ORDER BY 2 DESC LIMIT 3;
SELECT count(*) FROM dw.fact_book_sale;   -- permission denied: the star schema is internal
```

**Exercise.** Using only `dp.book_sales`, compare revenue on working days and days off
(column `working_day`).

## Lesson 9 – Add your own data product

The step-by-step guide [`templates/data-product/README.md`](../templates/data-product/README.md)
walks you through adding a product (a view in Inventory with books that have low stock) and removing
it again. You create a view and copy two YAML files – tests, integration, catalogue and the
*Data products* page pick it up without any change to the platform.

---

## When something goes wrong

| Symptom | What to do |
|---|---|
| A job shows `Exited (1)` | `docker compose logs <job>` shows why; fix it and run `docker compose up <job>` |
| `password authentication failed` | the volumes were created with older passwords from `.env` → `docker compose down -v` and start again |
| An Evidence page is empty or shows an error | `docker compose restart evidence`; loading the sources takes a minute or two (`docker compose logs -f evidence`) |
| All Evidence sources fail with `Unexpected end of JSON input` | delete `platform/evidence/.evidence/meta/query-cache/hashes.json`, then `docker compose restart evidence` |
| A `.sh` file fails with `\r: command not found` | the file got Windows line endings; the repository forces LF (`.gitattributes`) – clone again or convert the file |
| Port already in use | another program uses 3000, 5000, 8000, 8088 or 5433–5435; stop it or change the left number in `ports` |
| Everything is slow / containers restart | give Docker more memory |
| Building `superset` fails with `unable to find user root: no matching entries in passwd file` | a damaged copy of the base image in the Docker cache: `docker builder prune -af`, `docker pull apache/superset:6.1.0`, then `docker compose up -d --build superset`. `docker compose build --progress=plain superset` shows the full error message |
| `docker compose ps` returns `500 Internal Server Error` right after the start | Docker Desktop is overloaded while everything starts; wait a minute and try again |
| `permission denied` when a container mounts a folder (e.g. `/app/analytics`) | the repository may be in a protected folder such as `C:\Windows\System32` (the default folder of a terminal opened as administrator); clone it again into your own folder, e.g. `Documents` |
| The disk is full during the first start | start the system in parts ([README – Start in parts](../README.md#start-in-parts-less-disk-space-or-memory)); `docker system df` shows how much space Docker uses |

## Stop and clean up

```powershell
docker compose stop        # stop, keep the data
docker compose up -d       # start again later
docker compose down -v     # remove containers AND data volumes (next start rebuilds everything)
```

## Where to read next

- [`README.md`](../README.md) – overview, architecture diagram, versions, limitations.
- [`docker-compose.yml`](../docker-compose.yml) – every service, with short comments.
- `domains/*/products/*/` – all contracts and product descriptions.
