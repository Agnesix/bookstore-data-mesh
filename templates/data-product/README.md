# How to add a data product

A data product is registered by **one folder with two files** – nothing in the platform
(`platform/`, `docker-compose.yml`) has to change:

```
domains/<domain>/products/<product>/
    datacontract.odcs.yaml   what the data looks like and which rules it must pass (ODCS)
    dataproduct.yaml         what the product is for and how to reach it (ODPS)
```

The two files in this folder are a filled-in example: a product **`low_stock`** of the Inventory
domain (books with fewer than 5 copies in stock). Lines you have to adapt are marked `# CHANGE`.
This template folder is outside `domains/`, so the platform ignores it.

## 1. Publish the data in the domain

Pick the kind of product:

| Kind | What to do | Server type in the contract |
|---|---|---|
| Postgres view (Sales, Inventory, Sales warehouse) | add `CREATE VIEW dp.<product> ...` to the domain's data product SQL (`domains/<domain>/init/*data_products.sql`, warehouse: `domains/sales/warehouse/etl/05_data_products.sql`) | `postgres` |
| CSV file | put the file into `domains/<domain>/data/` | `local` |
| REST endpoint | add the endpoint to the domain's service | `api` |
| Combination of other products (consumer-aligned) | add `domains/<domain>/duckdb/NN_<product>.sql` that creates the table in DuckDB | `duckdb` |

Only schema `dp` is public; read access for `analyst_ro` and the REST API is granted automatically.
Do **not** write descriptions (`COMMENT ON`) in SQL – they come from the contract.

Example (Inventory):

```sql
CREATE VIEW dp.low_stock AS
SELECT isbn, quantity_in_stock, stock_status
FROM dp.stock_levels
WHERE stock_status IN ('low', 'out_of_stock');
```

Init scripts run only on an empty volume. To add the view to a database that is already running,
run the same statement once in it (login and password from `.env`):

```powershell
docker exec -it inventory_db psql -U <POSTGRES_USER> -d inventory
```

## 2. Copy the template

```powershell
Copy-Item -Recurse templates\data-product domains\inventory\products\low_stock
```

Then delete the copied `README.md` from the new folder (it is not part of the product).

## 3. Fill in the contract – `datacontract.odcs.yaml`

- `id` = `<domain>.<label>.<product>` (label: `dp` for Postgres, `file`, `api`, or the DuckDB schema).
- Server `docker` = where the platform jobs find the product; server `local` = from your computer.
- Columns: generate them instead of typing (prints a contract to the screen; copy the `properties`):

  ```powershell
  docker run --rm --network bookstore-mesh_mesh-net -e DATACONTRACT_POSTGRES_USERNAME=analyst_ro -e DATACONTRACT_POSTGRES_PASSWORD=analyst datacontract/cli:1.2.11 import postgres --source inventory_db --database inventory --schema dp --table low_stock
  ```

- Add a `description` to every column and the rules the data must pass (`quality`): unique keys
  (`unique: true`), required values (`required: true`), allowed values, SQL checks that count bad rows.
- Personal data: `classification: restricted` on the column, and visibility `private` / `invitation`
  in `dataproduct.yaml` – otherwise the platform stops the integration.

## 4. Fill in the description – `dataproduct.yaml`

`productID` must be the same as the contract `id`. Describe the purpose, who may use it
(`visibility`), how to reach it (`dataAccess`), how often it changes (`SLA`) and summarise the rules.

## 5. Check the two files (no database needed)

```powershell
docker compose run --rm --no-deps contract_tests_source validate
```

It validates both files against the official ODCS / ODPS schemas and checks that they agree
(same id, the contract exists, personal-data rule). It says exactly which line is wrong.

## 6. Run the platform

```powershell
docker compose up --build integration_publish
```

This one command runs the whole chain: descriptions into the database → validation and tests of all
source products (the gate) → integration (copies the new product into a new `analytics.duckdb`) → test of
the consumer product → publication of the new file for the dashboards. Every job must end with exit
code 0. Then refresh the catalogue and the
dashboards:

```powershell
docker compose up catalog_loader
```

```powershell
docker compose restart evidence
```

## 7. See it

- Evidence → **Data products** (http://localhost:3000/data-products): one more product.
- Evidence → **Domains → <your domain>**: the row *Data products* and the list at the bottom of
  the page include it (pages read the same platform list).
- Amundsen (http://localhost:5000): search for the product name.
- REST (Postgres products): e.g. http://localhost:3002/low_stock

## 8. Commit

Commit the product folder together with the SQL / file / endpoint that publishes the data. Later
changes: raise `version` in both files; a removed or renamed column is a breaking change → new major
version (`2.0.0`).

# How to remove a data product

The steps of adding, in reverse order: first withdraw the contract, then the data. (If the data
disappeared first while the contract stayed, the contract test would fail and stop the integration
of all products.)

1. Remove the product folder – this unregisters the product from the platform. If git already
   tracks the files, use `git rm`; if they were only added to the index, unstage them first:

   ```powershell
   git restore --staged domains\inventory\products\low_stock
   ```

   ```powershell
   Remove-Item -Recurse -Force domains\inventory\products\low_stock
   ```

2. Remove the data in the domain: the `CREATE VIEW` from the domain's SQL file, and the view from the
   running database (CSV: the file; REST: the endpoint; DuckDB: the domain SQL file):

   ```powershell
   docker exec -it inventory_db psql -U <POSTGRES_USER> -d inventory -c "DROP VIEW dp.low_stock;"
   ```

3. Run the platform again, so that every part forgets the product:

   ```powershell
   docker compose up integration_publish
   ```

   ```powershell
   docker compose up catalog_loader
   ```

   ```powershell
   docker compose restart evidence
   ```

4. Check: the page **Data products** and the domain page no longer list it; its REST address
   (e.g. http://localhost:3002/low_stock) answers 404.

Removing a product that others use is a breaking change for them: in a real data mesh, announce it
first (status `sunset` / `retired` in `dataproduct.yaml`) and remove it only later.
