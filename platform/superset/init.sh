#!/bin/bash
# One-off Superset setup (service superset_init). Safe to run again: every step is idempotent.
set -e

echo ">> Creating / migrating the metadata database"
superset db upgrade

echo ">> Admin account"
superset fab create-admin \
  --username admin --password "$SUPERSET_ADMIN_PASSWORD" \
  --firstname Admin --lastname User --email admin@bookstore.local

echo ">> Default roles and permissions"
superset init

echo ">> Dashboards stored in git (platform/superset/dashboards)"
# Must run before set-database-uri: the import creates connections with the uuids from the
# YAML files; set-database-uri then finds them by name and only refreshes the URI.
python /app/import_dashboards.py /app/dashboards

echo ">> Connections to data products (read-only)"
# Postgres domains: role analyst_ro can only SELECT from schema dp.
superset set-database-uri -d "Sales" \
  -u "postgresql+psycopg2://analyst_ro:${ANALYST_PASSWORD}@sales_db:5432/sales"
superset set-database-uri -d "Sales warehouse" \
  -u "postgresql+psycopg2://analyst_ro:${ANALYST_PASSWORD}@sales_dw:5432/sales_dw"
superset set-database-uri -d "Inventory" \
  -u "postgresql+psycopg2://analyst_ro:${ANALYST_PASSWORD}@inventory_db:5432/inventory"
# Platform DuckDB file: copies of all products + consumer domain Book Analytics.
superset set-database-uri -d "Analytics (DuckDB)" \
  -u "duckdb:////data/analytics.duckdb?access_mode=read_only"

echo ">> Superset is ready"
