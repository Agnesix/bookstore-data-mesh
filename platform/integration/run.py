"""
Platform: integration layer (DuckDB).

Builds the analytics database file from the data products of all domains.
The actual logic lives in SQL files; this script only:
  1. registers the Postgres credentials (passwords come from environment
     variables, which a .sql file cannot read),
  2. runs the platform's build.sql (1:1 copies of all data products),
  3. runs the SQL owned by domains that build their own products in
     DuckDB: every domains/<domain>/duckdb/*.sql file, in name order,
  4. swaps the finished file into place, so consumers (Superset, Evidence)
     never see a half-built database.
The platform provides the engine; the domains own the logic.

Every run rebuilds the file from scratch, so the result is always
reproducible from the sources.
"""
import glob
import os
import time

import duckdb

OUTPUT_PATH = os.getenv("OUTPUT_PATH", "/data/analytics.duckdb")
BUILD_SQL = os.getenv("BUILD_SQL", "/job/build.sql")
DOMAINS_DIR = os.getenv("DOMAINS_DIR", "/domains")
ANALYST_PASSWORD = os.environ["ANALYST_PASSWORD"]

POSTGRES_DOMAINS = {
    "sales_pg": ("sales_db", "sales"),
    "sales_dw_pg": ("sales_dw", "sales_dw"),
    "inventory_pg": ("inventory_db", "inventory"),
}


def quote(value: str) -> str:
    """SQL string literal (single quotes doubled)."""
    return "'" + value.replace("'", "''") + "'"


def main() -> None:
    started = time.time()
    os.makedirs(os.path.dirname(OUTPUT_PATH), exist_ok=True)
    tmp_path = OUTPUT_PATH + ".building"
    for leftover in (tmp_path, tmp_path + ".wal"):
        if os.path.exists(leftover):
            os.remove(leftover)

    con = duckdb.connect(tmp_path)

    for secret, (host, database) in POSTGRES_DOMAINS.items():
        con.execute(f"""
            CREATE SECRET {secret} (
                TYPE postgres, HOST {quote(host)}, PORT 5432, DATABASE {quote(database)},
                USER 'analyst_ro', PASSWORD {quote(ANALYST_PASSWORD)}
            )""")

    domain_sql = sorted(glob.glob(os.path.join(DOMAINS_DIR, "*", "duckdb", "*.sql")))
    for path in [BUILD_SQL] + domain_sql:
        print(f"Running {path} ...")
        with open(path, encoding="utf-8") as f:
            con.execute(f.read())

    tables = con.execute("""
        SELECT schema_name, table_name, estimated_size
        FROM duckdb_tables() WHERE database_name = current_database()
        ORDER BY schema_name, table_name""").fetchall()
    for schema, table, _ in tables:
        rows = con.execute(f'SELECT count(*) FROM "{schema}"."{table}"').fetchone()[0]
        print(f"  {schema + '.' + table:<30} {rows:>6} rows")

    con.execute("CHECKPOINT")
    con.close()
    os.replace(tmp_path, OUTPUT_PATH)
    print(f"Done: {OUTPUT_PATH} ({time.time() - started:.1f} s)")


if __name__ == "__main__":
    main()
