"""
Platform: integration layer (DuckDB).

Builds the analytics database file from the data products of all domains.
There is no hand-written list of products: every data contract
(domains/**/products/<product>/datacontract.odcs.yaml) says where its product
lives (server "docker") and which columns it has, and this script copies it.
Adding a product to the analytics layer = adding its contract.

  1. for every contract of a source product (postgres, CSV file or REST API)
     copy the product into the schema named after its database / domain,
     with the contract's descriptions as comments,
  2. skip columns the contract marks "classification: restricted" (personal
     data): they never reach the analytics layer (governance rule),
  3. list all data products (contract + product description) in the platform
     table mesh.data_products - the "shop window" of the mesh,
  4. run the SQL owned by domains that build their own products in DuckDB:
     every domains/<domain>/duckdb/*.sql file, in name order,
  5. move the finished file to the STAGED path (not yet seen by consumers).

The quality gate works PER PRODUCT. The contract tests write a result for every
product (RESULTS_DIR/source.json, consumer.json); a source product that failed
is not copied fresh - its last good copy is taken from the published file, so
one broken product does not stop the others. The job contract_tests_consumer
tests the consumer-aligned products in the staged file, and "python run.py
publish" (job integration_publish) replaces failed consumer products by their
last good copy and then swaps the staged file into the place read by Superset
and Evidence. mesh.data_products shows the test status and where the data of
each product comes from (fresh / last good copy / missing).
The platform provides the engine; the domains own the logic and the contracts.

Usage: python run.py [build | publish]   (default: build)

Every run rebuilds the file from scratch, so the result is always
reproducible from the sources.
"""
import glob
import json
import os
import sys
import time

import duckdb
import yaml

OUTPUT_PATH = os.getenv("OUTPUT_PATH", "/data/analytics.duckdb")          # read by consumers
STAGED_PATH = os.getenv("STAGED_PATH", "/data/analytics.staged.duckdb")   # waits for the tests
DOMAINS_DIR = os.getenv("DOMAINS_DIR", "/domains")
SERVER = os.getenv("CONTRACT_SERVER", "docker")
ANALYST_USER = "analyst_ro"
ANALYST_PASSWORD = os.environ.get("ANALYST_PASSWORD")  # needed by "build" only
RESULTS_DIR = os.getenv("RESULTS_DIR", "/data/contract_results")  # written by the contract tests


def quote(value: str) -> str:
    """SQL string literal (single quotes doubled)."""
    return "'" + str(value).replace("'", "''") + "'"


def ident(name: str) -> str:
    """SQL identifier in double quotes (keeps names like "PIN" as they are)."""
    return '"' + name.replace('"', '""') + '"'


def contract_paths() -> list:
    """Every contract in domains/ - the product folders are the only registry."""
    patterns = [os.path.join(DOMAINS_DIR, "*", "products", "*", "datacontract.odcs.yaml"),
                os.path.join(DOMAINS_DIR, "*", "*", "products", "*", "datacontract.odcs.yaml")]
    return sorted(p for pattern in patterns for p in glob.glob(pattern))


def rel_of(contract_path: str) -> str:
    """Product folder relative to domains/, e.g. sales/products/books (key of the test results)."""
    return os.path.relpath(os.path.dirname(contract_path), DOMAINS_DIR).replace(os.sep, "/")


def load_results(mode: str):
    """Per-product results of the contract tests ({folder: {passed, reason}}), or None."""
    path = os.path.join(RESULTS_DIR, f"{mode}.json")
    if not os.path.exists(path):
        print(f"No {mode} test results in {path}: every {mode} product counts as not tested")
        return None
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    print(f"Using {mode} test results from {data.get('tested_at')}")
    return data["results"]


def test_status(results, rel: str):
    """(contract_status, reason) of one product."""
    result = (results or {}).get(rel)
    if result is None:
        return "not tested", "no test result for this product"
    return ("passed", None) if result["passed"] else ("failed", result.get("reason"))


def attach_live(con) -> bool:
    """Attach the currently published file (read-only) to take last good copies from it."""
    if not os.path.exists(OUTPUT_PATH):
        return False
    con.execute(f"ATTACH {quote(OUTPUT_PATH)} AS live (READ_ONLY)")
    return True


def copy_last_good(con, has_live: bool, schema: str, name: str) -> bool:
    """Copy schema.name from the published file into the new one; False if there is none."""
    if not has_live or not con.execute(
            "SELECT count(*) FROM duckdb_tables() WHERE database_name = 'live' "
            "AND schema_name = ? AND table_name = ?", [schema, name]).fetchone()[0]:
        return False
    con.execute(f"CREATE TABLE {ident(schema)}.{ident(name)} AS SELECT * FROM live.{ident(schema)}.{ident(name)}")
    return True


def add_comments(con, table: str, obj: dict, public: list) -> None:
    if obj.get("description"):
        con.execute(f"COMMENT ON TABLE {table} IS {quote(obj['description'])}")
    for p in public:
        if p.get("description"):
            con.execute(f"COMMENT ON COLUMN {table}.{ident(p['name'])} IS {quote(p['description'])}")


def source_relation(con, server: dict, physical_name: str, attached: dict) -> str:
    """SQL expression that reads one product from its server."""
    kind = server["type"]
    if kind in ("postgres", "postgresql"):
        key = (server["host"], server.get("port", 5432), server["database"])
        if key not in attached:   # one ATTACH per database, as analyst_ro (sees only dp)
            alias = f"src_{len(attached)}"
            con.execute(f"""
                CREATE SECRET {alias}_secret (
                    TYPE postgres, HOST {quote(key[0])}, PORT {int(key[1])},
                    DATABASE {quote(key[2])},
                    USER {quote(ANALYST_USER)}, PASSWORD {quote(ANALYST_PASSWORD)})""")
            con.execute(f"ATTACH '' AS {alias} (TYPE postgres, SECRET {alias}_secret, READ_ONLY)")
            attached[key] = alias
        return f"{attached[key]}.{ident(server.get('schema', 'public'))}.{ident(physical_name)}"
    if kind == "local":
        return f"read_csv({quote(server['path'])}, header = true)"
    if kind == "api":
        return f"read_json({quote(server['location'])})"
    raise ValueError(f"unsupported server type '{kind}'")


def target_schema(contract: dict, server: dict) -> str:
    """Postgres products land in a schema named after their database (sales,
    sales_dw, inventory); files and APIs in a schema named after the domain."""
    if server["type"] in ("postgres", "postgresql"):
        return server["database"]
    return contract["domain"]


def copy_products(con, results, state: dict) -> None:
    """Fresh copy of every source product that passed its contract; for the others
    the last good copy from the published file (per-product quality gate)."""
    con.execute("SET force_download = true")  # read_json over HTTP (FastAPI answers HEAD with 405)
    has_live = attach_live(con)
    attached = {}
    for path in contract_paths():
        with open(path, encoding="utf-8") as f:
            contract = yaml.safe_load(f)
        server = next((s for s in contract.get("servers", []) if s["server"] == SERVER), None)
        if server is None:
            raise ValueError(f"{path}: no server '{SERVER}'")
        if server["type"] == "duckdb":
            continue  # built inside DuckDB by its own domain (step 3)
        schema = target_schema(contract, server)
        con.execute(f"CREATE SCHEMA IF NOT EXISTS {ident(schema)}")
        rel = rel_of(path)
        status, reason = test_status(results, rel)
        if status != "passed":   # quality gate: reuse the last published copy
            kept = all(copy_last_good(con, has_live, schema, obj.get("physicalName", obj["name"]))
                       for obj in contract["schema"])
            state[rel] = (status, reason, "last good copy" if kept else "missing")
            print(f"KEPT LAST GOOD COPY of {contract['id']} (contract {status}: {reason})" if kept else
                  f"SKIPPED {contract['id']} (contract {status}, and no good copy exists yet)")
            continue
        state[rel] = ("passed", None, "fresh")
        for obj in contract["schema"]:
            name = obj.get("physicalName", obj["name"])
            props = obj.get("properties", [])
            # governance: personal data (restricted) never reaches the analytics layer
            public = [p for p in props if p.get("classification") != "restricted"]
            skipped = [p["name"] for p in props if p.get("classification") == "restricted"]
            columns = ", ".join(ident(p["name"]) for p in public)
            table = f"{ident(schema)}.{ident(name)}"
            con.execute(f"CREATE TABLE {table} AS SELECT {columns} "
                        f"FROM {source_relation(con, server, name, attached)}")
            add_comments(con, table, obj, public)
            note = f" (restricted, not copied: {', '.join(skipped)})" if skipped else ""
            print(f"Copied {contract['id']} -> {schema}.{name}{note}")
    for alias in attached.values():
        con.execute(f"DETACH {alias}")
    if has_live:
        con.execute("DETACH live")


def list_products(con, state: dict) -> None:
    """Platform table mesh.data_products: one row per data product of the mesh,
    taken from its contract and product description (ODPS) - the "shop window"
    shown on the Evidence page Data products."""
    rows = []
    for path in contract_paths():
        folder = os.path.dirname(path)
        with open(path, encoding="utf-8") as f:
            contract = yaml.safe_load(f)
        with open(os.path.join(folder, "dataproduct.yaml"), encoding="utf-8") as f:
            product = yaml.safe_load(f)["product"]
        details = product["details"]["en"]
        props = [p for o in contract.get("schema") or [] for p in o.get("properties") or []]
        rules = sum(len(o.get("quality") or []) for o in contract.get("schema") or []) + \
            sum(len(p.get("quality") or []) for p in props)
        ports = list((product.get("dataAccess") or {}).values())
        sla = ((product.get("SLA") or {}).get("declarative") or {}).get("default") or {}
        frequency = next((d.get("objective") for d in sla.get("dimensions") or []
                          if d.get("dimension") == "updateFrequency"), None)
        members = (contract.get("team") or {}).get("members") or []
        rows.append((
            contract["id"], details.get("name"), contract.get("domain"),
            product.get("x-alignment"), details.get("type"), details.get("status"),
            str(details.get("productVersion")), details.get("visibility"),
            members[0]["username"] if members else None,
            details.get("description"), details.get("valueProposition"),
            ", ".join(sorted({p.get("outputPortType", "") for p in ports})),
            "\n".join(f"{(p.get('name') or {}).get('en', p.get('outputPortType'))}: "
                      f"{p.get('accessURL') or ' '.join(((p.get('description') or {}).get('en') or '').split())}"
                      for p in ports),
            frequency, len(props), rules,
            sum(1 for p in props if p.get("classification") == "restricted"),
            os.path.relpath(folder, DOMAINS_DIR).replace(os.sep, "/"),
            *state.get(rel_of(path), ("pending", None, "fresh")),
        ))
    con.execute("CREATE SCHEMA IF NOT EXISTS mesh")
    con.execute("""
        CREATE TABLE mesh.data_products (
            product_id VARCHAR, name VARCHAR, domain VARCHAR, alignment VARCHAR,
            type VARCHAR, status VARCHAR, version VARCHAR, visibility VARCHAR,
            owner VARCHAR, description VARCHAR, value_proposition VARCHAR,
            ports VARCHAR, access VARCHAR, update_frequency VARCHAR,
            columns INTEGER, quality_rules INTEGER, restricted_columns INTEGER,
            folder VARCHAR, contract_status VARCHAR, contract_reason VARCHAR, data_from VARCHAR)""")
    con.executemany("INSERT INTO mesh.data_products VALUES "
                    "(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", rows)
    con.execute("COMMENT ON TABLE mesh.data_products IS "
                "'All data products of the mesh, from their contracts and product descriptions (platform).'")
    print(f"Listed {len(rows)} data products in mesh.data_products")


def publish() -> int:
    """Swap the tested staged file into the place read by consumers (atomic).

    Consumer-aligned products that failed their contract are first replaced in
    the staged file by their last good copy from the published file, so only
    they stay old - everything else is published fresh."""
    if not os.path.exists(STAGED_PATH):
        print(f"Nothing to publish: {STAGED_PATH} does not exist (run the integration job first)")
        return 1
    results = load_results("consumer")
    con = duckdb.connect(STAGED_PATH)
    has_live = attach_live(con)
    for path in contract_paths():
        with open(path, encoding="utf-8") as f:
            contract = yaml.safe_load(f)
        server = next((s for s in contract.get("servers", []) if s["server"] == SERVER), None)
        if not server or server["type"] != "duckdb":
            continue
        rel = rel_of(path)
        status, reason = test_status(results, rel)
        data_from = "fresh"
        if status != "passed":
            data_from = "last good copy"
            for obj in contract["schema"]:
                schema, name = server.get("schema", "main"), obj.get("physicalName", obj["name"])
                con.execute(f"DROP TABLE IF EXISTS {ident(schema)}.{ident(name)}")
                if not copy_last_good(con, has_live, schema, name):
                    data_from = "missing"
            print(f"{contract['id']}: contract {status} ({reason}) -> " +
                  ("last good copy published" if data_from != "missing" else "not published (no good copy yet)"))
        con.execute("UPDATE mesh.data_products SET contract_status = ?, contract_reason = ?, data_from = ? "
                    "WHERE folder = ?", [status, reason, data_from, rel])
    if has_live:
        con.execute("DETACH live")
    con.execute("CHECKPOINT")
    con.close()
    for leftover in (STAGED_PATH + ".wal",):
        if os.path.exists(leftover):
            os.remove(leftover)
    os.replace(STAGED_PATH, OUTPUT_PATH)   # atomic: readers see the old or the new file
    print(f"Published: {STAGED_PATH} -> {OUTPUT_PATH}")
    return 0


def build() -> int:
    """Steps 1-5 of the module docstring; works in a temporary file until done."""
    if not ANALYST_PASSWORD:
        print("ANALYST_PASSWORD is not set")
        return 1
    started = time.time()
    os.makedirs(os.path.dirname(STAGED_PATH), exist_ok=True)
    tmp_path = STAGED_PATH + ".building"
    for leftover in (tmp_path, tmp_path + ".wal"):
        if os.path.exists(leftover):
            os.remove(leftover)

    con = duckdb.connect(tmp_path)
    state = {}
    copy_products(con, load_results("source"), state)
    list_products(con, state)

    for path in sorted(glob.glob(os.path.join(DOMAINS_DIR, "*", "duckdb", "*.sql"))):
        print(f"Running {path} ...")
        with open(path, encoding="utf-8") as f:
            con.execute(f.read())

    tables = con.execute("""
        SELECT schema_name, table_name FROM duckdb_tables()
        WHERE database_name = current_database()
        ORDER BY schema_name, table_name""").fetchall()
    for schema, table in tables:
        rows = con.execute(f"SELECT count(*) FROM {ident(schema)}.{ident(table)}").fetchone()[0]
        print(f"  {schema + '.' + table:<30} {rows:>6} rows")

    con.execute("CHECKPOINT")
    con.close()
    os.replace(tmp_path, STAGED_PATH)
    print(f"Done: {STAGED_PATH} ({time.time() - started:.1f} s) - staged; consumers still read "
          f"{OUTPUT_PATH} until the consumer contracts pass and the file is published")
    return 0


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "build"
    if mode not in ("build", "publish"):
        sys.exit(f"unknown mode '{mode}' (use build or publish)")
    sys.exit(build() if mode == "build" else publish())
