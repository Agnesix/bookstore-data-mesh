ARG SUPERSET_VERSION
FROM apache/superset:${SUPERSET_VERSION}

USER root

# Drivers missing in the official image: PostgreSQL and DuckDB (analytics.duckdb)
RUN uv pip install --python /app/.venv/bin/python --no-cache psycopg2-binary==2.9.10 duckdb==1.4.4 duckdb-engine==0.17.0

# /app/pythonpath is on PYTHONPATH, so Superset loads this config automatically
COPY superset_config.py /app/pythonpath/

COPY init.sh /app/init.sh

COPY import_dashboards.py /app/import_dashboards.py

USER superset
