"""
Platform: checks of data products against their contracts.

Runs inside the datacontract-cli image (it has Python and its libraries, but
no shell). Finds every product folder by itself, so adding a product needs no
change here or in docker-compose.yml:

    domains/<domain>/products/<product>/          (or domains/<domain>/<system>/products/...)
        datacontract.odcs.yaml   Open Data Contract Standard v3.2.0 - schema + tested rules
        dataproduct.yaml         Open Data Product Specification 4.2 - product description

Usage:
    python run.py source     validate ALL product folders, then test every
                             source-aligned product (gate before integration)
    python run.py consumer   test the consumer-aligned products, built by the
                             integration job in DuckDB; with CONSUMER_DATABASE
                             set, in that (staged, not yet published) file
    python run.py validate   only validate (no database needed); exit 1 on errors
    python run.py describe   write the descriptions of the contracts into the
                             Postgres products (COMMENT ON) and let PostgREST
                             reload them; needs the owner login of the databases
                             (POSTGRES_USER / POSTGRES_PASSWORD)

The gate works PER PRODUCT: "source" and "consumer" test each contract on its
own and write the result of every product to RESULTS_DIR/<mode>.json
(passed or failed, with the reason). The integration job then takes fresh
data only from products that passed and keeps the last good copy of the
others - one broken product does not stop the rest of the mesh. These two
modes end with exit code 0 when the results were written (a crash = exit 1,
which stops the chain).

Validation = both files against the official JSON schemas (stored in
schemas/, so it works offline) + consistency between them + governance
rules of the platform (personal data only in products with limited
visibility). Tests = the datacontract-cli "ci" command on server "docker"
of each contract.
Descriptions live only in the contracts; "describe" copies them to the
databases so that psql users and the PostgREST API documentation see them too.
"""
import datetime
import functools
import glob
import json
import os
import re
import subprocess
import sys
from urllib.parse import urlparse

import jsonschema
import yaml

DOMAINS_DIR = os.getenv("DOMAINS_DIR", "/domains")
SCHEMAS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "schemas")
SERVER = "docker"
CONTRACT_FILE = "datacontract.odcs.yaml"
PRODUCT_FILE = "dataproduct.yaml"
RESULTS_DIR = os.getenv("RESULTS_DIR", "/data/contract_results")
# ODPS visibilities that limit who may use a product; columns classified
# "restricted" (personal data) are allowed only in such products.
LIMITED_VISIBILITY = {"private", "invitation"}


def product_dirs() -> list:
    patterns = [os.path.join(DOMAINS_DIR, "*", "products", "*"),
                os.path.join(DOMAINS_DIR, "*", "*", "products", "*")]
    return sorted(d for p in patterns for d in glob.glob(p) if os.path.isdir(d))


def load_yaml(path: str):
    with open(path, encoding="utf-8") as f:
        return yaml.safe_load(f)


@functools.lru_cache(maxsize=None)
def schema_validator(file_name: str):
    with open(os.path.join(SCHEMAS_DIR, file_name), encoding="utf-8") as f:
        schema = json.load(f)
    checker = jsonschema.FormatChecker()

    # The image lacks the optional library that checks "uri"; a simple own check:
    # an absolute URI must have a scheme (https:, postgresql:, ...).
    @checker.checks("uri")
    def is_uri(value) -> bool:
        return not isinstance(value, str) or bool(urlparse(value).scheme)

    cls = jsonschema.validators.validator_for(schema)
    return cls(schema, format_checker=checker)


def docker_server(contract: dict):
    return next((s for s in contract.get("servers") or [] if s.get("server") == SERVER), None)


def rel_of(folder: str) -> str:
    return os.path.relpath(folder, DOMAINS_DIR).replace(os.sep, "/")


def validate(dirs: list) -> dict:
    """Returns {product folder: [error messages]} for the folders with errors."""
    found = {}
    for d in dirs:
        errors = validate_folder(d)
        if errors:
            found[rel_of(d)] = errors
        print(f"  checked {rel_of(d)}")
    return found


def validate_folder(d: str) -> list:
    """Error messages of one product folder (empty list = valid)."""
    odcs = schema_validator("odcs-json-schema-v3.2.0.json")
    odps = schema_validator("odps-v4.2.json")
    errors = []
    contract_path, product_path = os.path.join(d, CONTRACT_FILE), os.path.join(d, PRODUCT_FILE)
    missing = [f for f in (CONTRACT_FILE, PRODUCT_FILE) if not os.path.exists(os.path.join(d, f))]
    if missing:
        return [f"missing {', '.join(missing)}"]
    try:
        contract, product = load_yaml(contract_path), load_yaml(product_path)
    except yaml.YAMLError as error:
        return [f"not valid YAML: {error}"]
    for name, validator, doc in (("ODCS", odcs, contract), ("ODPS", odps, product)):
        for e in sorted(validator.iter_errors(doc), key=lambda e: list(e.absolute_path)):
            where = "/".join(str(p) for p in e.absolute_path) or "(root)"
            errors.append(f"{name} {where}: {e.message}")
    # consistency between the two files
    details = ((product.get("product") or {}).get("details") or {}).get("en") or {}
    if details.get("productID") != contract.get("id"):
        errors.append(f"productID '{details.get('productID')}' differs from contract id '{contract.get('id')}'")
    ref = (((product.get("product") or {}).get("contract") or {}).get("default") or {}).get("$ref")
    if ref and not os.path.exists(os.path.normpath(os.path.join(d, ref))):
        errors.append(f"contract $ref '{ref}' does not exist")
    # Governance rule: personal data only in products shared with chosen consumers
    restricted = [p["name"] for o in contract.get("schema") or []
                  for p in o.get("properties") or [] if p.get("classification") == "restricted"]
    visibility = details.get("visibility")
    if restricted and visibility not in LIMITED_VISIBILITY:
        errors.append(f"restricted column(s) {', '.join(restricted)} in a product with "
                      f"visibility '{visibility}' - publish them only with visibility "
                      f"{' or '.join(sorted(LIMITED_VISIBILITY))}, or remove them")
    server = docker_server(contract)
    if server is None:
        errors.append(f"contract has no server '{SERVER}'")
    else:
        consumer = (product.get("product") or {}).get("x-alignment") == "consumer-aligned"
        if consumer != (server.get("type") == "duckdb"):
            errors.append(f"x-alignment and server type disagree "
                          "(consumer-aligned products live in the DuckDB analytics file)")
    return errors


def contracts_of(dirs: list, consumer: bool) -> list:
    """Contract paths of source-aligned (consumer=False) or consumer-aligned products
    (folders whose contract cannot be read are left out - validation reports them)."""
    paths = []
    for d in dirs:
        path = os.path.join(d, CONTRACT_FILE)
        try:
            server = docker_server(load_yaml(path) or {})
        except (OSError, yaml.YAMLError):
            continue
        if server and (server.get("type") == "duckdb") == consumer:
            paths.append(path)
    return paths


def first_error(output: str):
    """First numbered error line of a "datacontract ci" run, e.g. "1) payment_method ..."."""
    lines = output.splitlines()
    for i, line in enumerate(lines):
        if re.match(r"^\d+\) ", line.strip()):
            text = line.strip()[3:]
            if i + 1 < len(lines) and not re.match(r"^\d+\) |See ", lines[i + 1].strip()):
                text += " " + lines[i + 1].strip()  # the CLI wraps long messages
            return text[:240]
    return "data does not meet the contract (see the job log)"


def test_products(dirs: list, mode: str, invalid: dict) -> dict:
    """Tests every contract of the mode on its own; returns {folder: result}."""
    staged = os.getenv("CONSUMER_DATABASE") if mode == "consumer" else None
    if staged:
        print(f"Consumer products are tested in the staged file {staged} (not yet published)")
    results = {}
    for path in contracts_of(dirs, consumer=(mode == "consumer")):
        rel = rel_of(os.path.dirname(path))
        contract_id = (load_yaml(path) or {}).get("id")
        if rel in invalid:
            results[rel] = {"id": contract_id, "passed": False,
                            "reason": "invalid product files: " + invalid[rel][0][:200]}
            print(f"  {rel}: NOT TESTED - invalid product files")
            continue
        # datacontract-cli checks columns, types and quality rules; exit 0 = passed
        run = subprocess.run(["datacontract", "ci", "--server", SERVER,
                              with_database(path, staged) if staged else path],
                             capture_output=True, text=True)
        print(run.stdout + run.stderr, end="")
        passed = run.returncode == 0
        results[rel] = {"id": contract_id, "passed": passed,
                        "reason": None if passed else first_error(run.stdout + run.stderr)}
    # folders whose contract cannot even be read count as failed source products
    if mode == "source":
        readable = {rel_of(os.path.dirname(p)) for c in (True, False) for p in contracts_of(dirs, c)}
        for rel, errors in invalid.items():
            if rel not in readable:
                results[rel] = {"id": None, "passed": False,
                                "reason": "invalid product files: " + errors[0][:200]}
    return results


def write_results(mode: str, results: dict) -> None:
    os.makedirs(RESULTS_DIR, exist_ok=True)
    target = os.path.join(RESULTS_DIR, f"{mode}.json")
    # write .tmp, then rename: a reader never sees a half-written file
    with open(target + ".tmp", "w", encoding="utf-8") as f:
        json.dump({"tested_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
                   "results": results}, f, indent=2)
    os.replace(target + ".tmp", target)
    failed = {rel: r for rel, r in results.items() if not r["passed"]}
    print(f"Results of {len(results)} {mode} products written to {target}")
    for rel, r in sorted(results.items()):
        print(f"  {'passed' if r['passed'] else 'FAILED':6}  {rel}" + (f"  - {r['reason']}" if r["reason"] else ""))
    if failed:
        print(f"{len(failed)} of {len(results)} {mode} products FAILED their contract: the platform keeps "
              f"their last good copy, the other products are integrated as usual.")


def with_database(path: str, database: str) -> str:
    """Copy of a DuckDB contract whose server "docker" points to another file
    (the staged analytics file); the contract in the repository is unchanged."""
    contract = load_yaml(path)
    docker_server(contract)["database"] = database
    copy = os.path.join("/tmp", os.path.relpath(path, DOMAINS_DIR).replace(os.sep, "_"))
    with open(copy, "w", encoding="utf-8") as f:
        yaml.safe_dump(contract, f, sort_keys=False, allow_unicode=True)
    return copy


def describe(dirs: list) -> int:
    """COMMENT ON the Postgres products and their columns, from the contracts.

    Every column of the relation gets the contract's description, or no
    comment if the contract has none - so the contract is the only source.
    """
    import psycopg
    from psycopg import sql

    user, password = os.environ["POSTGRES_USER"], os.environ["POSTGRES_PASSWORD"]
    databases = {}  # (host, port, database) -> list of (schema, object, contract id)
    for d in dirs:
        contract = load_yaml(os.path.join(d, CONTRACT_FILE))
        server = docker_server(contract)
        if server and server.get("type") in ("postgres", "postgresql"):
            key = (server["host"], int(server.get("port", 5432)), server["database"])
            for obj in contract.get("schema") or []:
                databases.setdefault(key, []).append((server.get("schema", "public"), obj, contract["id"]))

    for (host, port, database), objects in sorted(databases.items()):
        with psycopg.connect(host=host, port=port, dbname=database, user=user,
                             password=password, connect_timeout=10, autocommit=True) as con:
            for schema, obj, contract_id in objects:
                name = obj.get("physicalName", obj["name"])
                row = con.execute("""SELECT c.relkind FROM pg_class c JOIN pg_namespace n
                                     ON n.oid = c.relnamespace WHERE n.nspname = %s AND c.relname = %s""",
                                  (schema, name)).fetchone()
                if row is None:
                    raise RuntimeError(f"{contract_id}: {schema}.{name} not found in {database}")
                kind = {"v": "VIEW", "m": "MATERIALIZED VIEW"}.get(row[0], "TABLE")
                relation = sql.Identifier(schema, name)
                con.execute(sql.SQL("COMMENT ON {} {} IS {}").format(
                    sql.SQL(kind), relation, sql.Literal(obj.get("description"))))
                texts = {p["name"]: p.get("description") for p in obj.get("properties") or []}
                columns = [r[0] for r in con.execute("""
                    SELECT a.attname FROM pg_attribute a
                    WHERE a.attrelid = %s::regclass AND a.attnum > 0 AND NOT a.attisdropped
                    ORDER BY a.attnum""", (f'"{schema}"."{name}"',)).fetchall()]
                for column in columns:
                    con.execute(sql.SQL("COMMENT ON COLUMN {} IS {}").format(
                        sql.Identifier(schema, name, column), sql.Literal(texts.get(column))))
                described = sum(1 for c in columns if texts.get(c))
                print(f"  {contract_id}: {database}.{schema}.{name} ({described}/{len(columns)} columns described)")
            con.execute("NOTIFY pgrst, 'reload schema'")  # PostgREST shows the new descriptions
    print(f"Descriptions written to {len(databases)} databases")
    return 0


def main() -> int:
    mode = sys.argv[1] if len(sys.argv) > 1 else "source"
    if mode not in ("source", "consumer", "validate", "describe"):
        print(__doc__)
        return 2
    dirs = product_dirs()
    print(f"Found {len(dirs)} product folders in {DOMAINS_DIR}")
    if mode == "describe":
        return describe(dirs)

    invalid = validate(dirs)
    if invalid:
        print(f"Validation FAILED for {len(invalid)} product folder(s):")
        for rel, errors in sorted(invalid.items()):
            for e in errors:
                print(f"  - {rel}: {e}")
    else:
        print(f"Validation passed: {len(dirs)} contracts (ODCS v3.2.0) and product descriptions (ODPS 4.2)")
    if mode == "validate":
        return 1 if invalid else 0

    results = test_products(dirs, mode, invalid)
    write_results(mode, results)
    return 0


if __name__ == "__main__":
    sys.exit(main())
