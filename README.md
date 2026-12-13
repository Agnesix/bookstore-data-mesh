# Data Mesh – Bookstore

A working skeleton of a **data mesh** for a fictional bookstore, built for an engineering thesis.
Everything runs locally with Docker, uses only free tools and is rebuilt from text files in this
repository (SQL, YAML, CSV, Markdown) – no binary database files, no manual setup in the UI.

Start with the hands-on tutorial [`docs/TUTORIAL.md`](docs/TUTORIAL.md): it starts the
system step by step and explains every part with small exercises.

## What is a data mesh (in one paragraph)

In a classic setup, one central team copies the data of the whole company into one warehouse.
In a data mesh, **each business area (domain) owns its data and publishes it as a data product** –
a well-described, ready-to-use dataset with a clear owner and a stable interface. A shared
**self-serve platform** gives domains common tools, and **federated governance** sets common rules
(naming, access). This project shows these four principles on a small, understandable example.

## Domains and data products

| Domain | Owner | Technology | Data products (public interface) | Type |
|---|---|---|---|---|
| **Sales** | sales team | PostgreSQL `sales_db` | schema `dp`: `books`, `sales_lines`, `sales_by_book`, `sales_monthly` (SQL + REST) | source-aligned |
| **Sales – data warehouse** | sales team | PostgreSQL `sales_dw` (star schema `dw`, ETL job `sales_dw_etl`) | schema `dp`: `book_sales` (one wide table) | source-aligned |
| **Inventory** | inventory team | PostgreSQL `inventory_db` | schema `dp`: `stock_levels` (with `stock_status`) (SQL + REST) | source-aligned |
| **Reviews** | reviews team | MongoDB `reviews_db` behind a FastAPI service `reviews_api` | REST: `/reviews` (`?isbn`, `?min_rating`), `/ratings` | source-aligned |
| **Sellers (HR)** | HR team | CSV files | `salespeople.csv`, `bookstores.csv` | source-aligned |
| **Book Analytics** | analytics team | SQL run on the platform's DuckDB engine | `book_analytics.book_overview` (sales + stock + rating per book) | consumer-aligned |

Each domain picks its own technology. Internal tables (`public` in the Sales and Inventory databases,
`dw` in the warehouse) are hidden: consumers can read **only** the `dp` schema (*data products*).
The book identifier is always `isbn`.

Data volume: 3000 books, 10 000 bills (54 671 sale lines), 701 employees in 100 bookstores,
7544 reviews of 2100 books. Stock levels and reviews are **synthetic** (generated so that all domains
cover the same books).

## Data products as code: contract + description

Every data product has its own folder `domains/<domain>/products/<product>/` (the warehouse:
`domains/sales/warehouse/products/`) with two files:

- `datacontract.odcs.yaml` – the **data contract** ([Open Data Contract Standard](https://bitol-io.github.io/open-data-contract-standard)
  v3.2.0, Bitol / LF AI & Data): where the product lives, owner, columns with types and
  descriptions, personal data marked `classification: restricted`, and **quality rules** that are
  tested automatically (keys, allowed values, consistency such as *revenue = price x copies*).
- `dataproduct.yaml` – the **product description** ([Open Data Product Specification](https://opendataproducts.org/v4.2/)
  4.2, Linux Foundation): purpose, value, type, status, version, access ports (SQL, REST, file),
  update frequency, quality summary, licence; it points to the contract next to it.

The platform reads these files – there is no list of products anywhere else:

| Platform job | Reads | Does |
|---|---|---|
| `contract_descriptions` | contracts | writes the descriptions into the Postgres products (`COMMENT ON`, also shown by PostgREST) |
| `contract_tests_source` | contracts + descriptions | validates all files against the official schemas and the platform's **governance rule** (personal data only in products with limited visibility), then tests **each** source-aligned product and records the result per product (`contract_results/source.json`) |
| `integration` | contracts + descriptions + test results | copies every source product **that passed** into a new `analytics.duckdb`, **without restricted columns**; a product that failed keeps its **last good copy**; lists all products with their test status in `mesh.data_products` (Evidence page *Data products*) |
| `contract_tests_consumer` | contracts | tests the consumer-aligned product in the new, not yet published file |
| `integration_publish` | test results | a consumer product that failed is replaced by its last good copy, then the new `analytics.duckdb` is published (atomic swap) – dashboards never see a product that fails its contract |
| `catalog_loader` | contracts + descriptions | fills the Amundsen catalogue |

**Federated governance example – personal data.** A column classified `restricted` may only appear in a
product whose visibility is limited (`private` / `invitation`). The HR file `salespeople` (PIN, date of
birth) is shared by invitation with the Sales warehouse only; the Sales product `sales_lines` publishes
a pseudonym `seller_id` instead of the seller's PIN (contract v2.0.0) – the mapping table stays inside
the Sales domain, and the pseudonyms are numbered in a hashed order so they do not reveal age.

So a new product = the view / endpoint / file + its two YAML files; tests, integration, catalogue and
descriptions follow without changing the platform. Step-by-step guide with a filled-in example:
[`templates/data-product/`](templates/data-product/README.md).

## Architecture

```mermaid
flowchart LR
    subgraph domains["Domains (own their data)"]
        direction TB
        sales[("Sales<br/>PostgreSQL")]
        dw[("Sales warehouse<br/>PostgreSQL, star schema")]
        inv[("Inventory<br/>PostgreSQL")]
        rev[("Reviews<br/>MongoDB")]
        hr["Sellers (HR)<br/>CSV files"]
        ba["Book Analytics<br/>SQL (consumer-aligned)"]
    end

    subgraph interfaces["Interfaces"]
        direction TB
        sales_api["sales_api<br/>PostgREST"]
        inv_api["inventory_api<br/>PostgREST"]
        rev_api["reviews_api<br/>FastAPI"]
    end

    subgraph platform["Self-serve platform"]
        direction TB
        duck[("integration<br/>DuckDB analytics.duckdb")]
        cat["Amundsen<br/>data catalogue"]
        tests["contract tests + validation<br/>(quality gate)"]
        roles["shared roles<br/>analyst_ro, web_anon"]
    end

    subgraph consumers["Consumers"]
        direction TB
        evidence["Evidence<br/>dashboards as code"]
        superset["Superset<br/>self-service exploration"]
    end

    contracts["Data contracts (ODCS)<br/>product descriptions (ODPS)"]
    auth["JWT authorization<br/>(planned)"]:::future

    sales --> sales_api
    inv --> inv_api
    rev --> rev_api
    sales -- "bills" --> dw
    hr -- "employees" --> dw

    sales --> duck
    dw --> duck
    inv --> duck
    rev_api --> duck
    hr --> duck
    ba -- "domain SQL" --> duck

    duck --> evidence
    duck --> superset
    sales --> evidence
    inv --> evidence
    dw --> evidence
    sales --> superset
    inv --> superset
    dw --> superset

    domains --- contracts
    contracts --> tests
    tests -- "gate" --> duck
    contracts --> duck
    contracts --> cat
    auth -.-> interfaces

    classDef future stroke-dasharray: 5 5
```

Dashed elements are planned (not built yet).

### Platform components (`platform/`)

- **Shared database roles** (`postgres/99_roles.sh`) – the same in every Postgres domain:
  `analyst_ro` (login, read-only access to `dp`), `web_anon` and `authenticator` (for PostgREST).
- **Contracts** (`contracts/`) – one script (`run.py`) run in the datacontract-cli image by three
  jobs: `describe` (descriptions into Postgres), `source` (validation + tests before integration),
  `consumer` (tests after integration). The official ODCS and ODPS JSON schemas are stored in
  `contracts/schemas/`, so validation works offline.
- **Integration** (`integration/`) – a one-off DuckDB job that builds `analytics.duckdb` from the
  contracts. The platform only **copies published products 1:1, minus restricted columns** (no
  business logic); joined products are owned by a domain (`domains/*/duckdb/*.sql`) and executed
  by the job afterwards.
- **Catalogue** (`catalog/`) – Amundsen + a loader that builds the catalogue from the contracts and
  product descriptions (it does not connect to the domains; the contract tests check them).
- **Evidence** (`evidence/`) – a page **Data products** listing every product of the mesh (built by
  the integration job from the contracts and product descriptions, table `mesh.data_products`), and
  a "business card" page for each domain; Sales, Inventory and
  the warehouse are read directly from the domain, so a failure of one domain affects only its page.
  The page **Business questions** answers the questions of the bookstore case with plain SQL on
  published products only (`dp.book_sales`, `book_overview`).
- **Superset** (`superset/`) – SQL Lab and charts for self-service; the dashboard is stored as YAML
  and imported at start-up.

## Repository layout

```
domains/
  sales/              init/ (operational DB + dp views), products/
    warehouse/        init/ (star schema), etl/, reference/ (CSV), products/
  inventory/          init/, products/
  reviews/            init/ (Mongo seed), service/ (FastAPI), products/
  sellers/            data/ (CSV), products/
  book-analytics/     duckdb/ (product SQL), products/
  */products/<name>/  datacontract.odcs.yaml (ODCS) + dataproduct.yaml (ODPS)
platform/
  postgres/           shared roles
  contracts/          validation, tests and descriptions from the contracts (+ official schemas)
  integration/        DuckDB job
  catalog/            Amundsen loader
  evidence/           dashboards as code
  superset/           Superset image, init script, dashboard export
templates/
  data-product/       template + guide for adding a data product
docs/
  TUTORIAL.md         hands-on tutorial for students
docker-compose.yml    all services (with comments)
.env.example          versions and passwords (copy to .env)
```

## How to run

Requirements: Docker Desktop (with Docker Compose v2), at least **4 GB of memory** for Docker
and about **15 GB of free disk space** (images ~12 GB, data ~1.5 GB). Commands are for
PowerShell (on macOS / Linux use `cp` instead of `Copy-Item`).

1. Get the code and create the configuration file:
   ```powershell
   git clone https://github.com/Agnesix/bookstore-data-mesh.git
   cd bookstore-data-mesh
   Copy-Item .env.example .env
   ```
   Open `.env` and change every `change_it` value (letters and digits only – the passwords are
   put into connection URLs).
2. Start everything (the first start takes several minutes: images are downloaded and built):
   ```powershell
   docker compose up -d --build
   ```
3. Check the state – long-running services should be `running` / `healthy`; one-off jobs
   (`sales_dw_etl`, `contract_descriptions`, `contract_tests_source`, `integration`,
   `contract_tests_consumer`, `integration_publish`, `superset_init`, `catalog_loader`) should end with
   `exited (0)`:
   ```powershell
   docker compose ps -a
   ```
4. Open http://localhost:3000 (Evidence needs a few more minutes on the first start to install its
   packages and load the data). All addresses are listed under [Where to look](#where-to-look).

### Start in parts (less disk space or memory)

`docker compose up` with service names starts only those services and what they depend on. Start
the parts in this order; each one can be added later without restarting the others.

| Step | Command | Starts | Disk (images) |
|---|---|---|---|
| 1. Domains + data chain (the core) | `docker compose up -d --build integration_publish sales_api inventory_api` | domain databases, REST APIs (:3001, :3002, :8000), ETL → contract tests → integration → publishing | ~4 GB |
| 2. Evidence dashboards | `docker compose up -d evidence` | http://localhost:3000 | ~2.3 GB |
| 3. Superset (optional) | `docker compose up -d --build superset` | http://localhost:8088 | ~1.4 GB |
| 4. Amundsen catalogue (optional) | `docker compose up -d --build catalog_loader amundsen_frontend` | http://localhost:5000 | ~5 GB, ~1.6 GB of memory |

After step 1 every job in `docker compose ps -a` should show `Exited (0)` and
`docker compose logs integration_publish` should end with `Published: ...`.
A plain `docker compose up -d` (without service names) starts everything again, Amundsen included.

Useful commands:

| What | Command |
|---|---|
| Test the contracts, rebuild and publish `analytics.duckdb` (whole chain, with logs) | `docker compose up --build integration_publish` |
| Reload the Sales warehouse (then its descriptions) | `docker compose up sales_dw_etl contract_descriptions` |
| Refresh the catalogue | `docker compose up catalog_loader` |
| Reload Evidence data | `docker compose restart evidence` |
| Check only the product files (no database needed) | `docker compose run --rm --no-deps contract_tests_source validate` |
| Log of one job or service | `docker compose logs <service>` |
| Stop (data is kept) / start again | `docker compose stop` / `docker compose up -d` |
| Start from scratch (deletes all data volumes) | `docker compose down -v; docker compose up -d --build` |

Database init scripts run only on an empty volume – after changing them, recreate the volume.
Common problems and their fixes: [tutorial – When something goes wrong](docs/TUTORIAL.md#when-something-goes-wrong).

## Where to look

| Service | Address | Login |
|---|---|---|
| Evidence dashboards | http://localhost:3000 (all products: /data-products, business questions: /business-questions) | – |
| Superset | http://localhost:8088 | `admin` / `SUPERSET_ADMIN_PASSWORD` |
| Amundsen catalogue | http://localhost:5000 | – |
| Reviews API (Swagger) | http://localhost:8000/docs | – |
| Sales REST (PostgREST) | http://localhost:3001/sales_by_book?limit=5 | – |
| Inventory REST (PostgREST) | http://localhost:3002/stock_levels?stock_status=eq.out_of_stock | – |
| Sales SQL | `localhost:5433`, database `sales` | `analyst_ro` / `ANALYST_PASSWORD` |
| Inventory SQL | `localhost:5434`, database `inventory` | `analyst_ro` / `ANALYST_PASSWORD` |
| Sales warehouse SQL | `localhost:5435`, database `sales_dw` | `analyst_ro` / `ANALYST_PASSWORD` |
| MongoDB (local only) | `127.0.0.1:27017` | – |

The `http://` addresses open in a browser. The SQL and MongoDB rows are database ports, not web
pages – a browser shows an error there even when the database works; connect with a database
client instead (`psql` as below, DBeaver, pgAdmin, MongoDB Compass).

Example – a consumer sees the product but not the domain's internal tables:

```powershell
docker exec -e PGPASSWORD=<ANALYST_PASSWORD> sales_db psql -h localhost -U analyst_ro -d sales -c "SELECT count(*) FROM dp.books" -c "SELECT count(*) FROM public.book"
```

The first query returns 3000, the second ends with `permission denied`.

## Tools and versions

All versions are pinned (`.env`, `requirements.txt`, `package.json`).

| Tool | Version | Role |
|---|---|---|
| PostgreSQL | 15.17 | Sales, Sales warehouse, Inventory, Superset metadata |
| MongoDB | 7.0 | Reviews |
| FastAPI (Python 3.12) | 0.115.6 | Reviews API |
| PostgREST | 14.1 | REST for Postgres domains without code |
| DuckDB | 1.4.4 | integration engine |
| datacontract-cli | 1.2.11 | data contract tests (ODCS v3.2.0; product descriptions: ODPS 4.2) |
| Evidence | 40.1.8 | dashboards as code |
| Apache Superset | 6.1.0 | self-service BI |
| Amundsen | metadata 3.13.0, search 4.2.0, frontend 4.3.0 (neo4j 3.5.26, Elasticsearch 8.0.0) | data catalogue |

## Limitations

This is a skeleton meant to explain the idea, not a production system.

- **Synthetic data** – stock levels and most reviews are generated; sales and HR data come from
  a course project, not from a real bookstore.
- **Snapshots, not live data** – `analytics.duckdb` and the warehouse are rebuilt by one-off jobs
  (full reload, no incremental refresh and no history of changes in dimensions yet).
- **Simple security** – one read-only role for all consumers, one Superset admin, REST APIs without
  authentication, MongoDB without a password (reachable only from this computer). Passwords live in
  a local `.env` file.
- **Quality gate per product, last good copy only** – a product that fails its contract keeps its
  last good copy in the analytics layer; there is no history of older versions, and on the very first
  start (no good copy yet) a failing source product is missing, which also stops the consumer product
  built from it.
- **Contracts are not versioned yet** – a breaking change has no `v2` side by side.
- **Amundsen is archived** – the last released versions are used (pinned by digest). It has no
  native "domain" or "data product" concepts; they are shown with tags, badges and owners.
- **Evidence runs as a development server** (not a static production build).
- **Single machine** – all domains run in one Docker Compose project; in a real data mesh
  each domain would deploy its systems independently.

## Next steps

- Contract versioning (breaking-change check with `datacontract breaking`, products `_v2`).
- Authorization with JWT in PostgREST, separate roles per consumer, Superset users per domain.
- Incremental warehouse refresh with history of changes (SCD type 2).
