ARG SUPERSET_VERSION
FROM apache/superset:${SUPERSET_VERSION}

USER root

RUN uv pip install --python /app/.venv/bin/python --no-cache psycopg2-binary==2.9.10 duckdb==1.4.4 duckdb-engine==0.17.0

COPY superset_config.py /app/pythonpath/

COPY init.sh /app/init.sh

COPY import_dashboards.py /app/import_dashboards.py

USER superset
