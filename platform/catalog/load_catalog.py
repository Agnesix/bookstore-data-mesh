"""
Platform: data catalogue loader (Amundsen).

Every domain describes its own data products in domains/<domain>/catalog.yml:
who owns them, where they live and (where the source cannot say it itself)
what they mean. A domain with more than one system (e.g. Sales: operational
database + data warehouse) adds one more catalog.yml per system in a
subfolder, domains/<domain>/<system>/catalog.yml.
This script is the platform part - it only:
  1. reads every domains/*/catalog.yml and domains/*/*/catalog.yml,
  2. asks each source for its technical metadata (columns, types and the
     descriptions the domain keeps in the source, e.g. COMMENT ON in Postgres),
  3. writes tables, columns, descriptions, tags, badges and owners into
     Amundsen's graph database (Neo4j),
  4. rebuilds Amundsen's search index (Elasticsearch) from the graph.
The platform provides the engine; the domains own the descriptions.

Every run rebuilds the catalogue from scratch, so it always matches git:
a product removed from catalog.yml disappears from Amundsen. Edits made in
the Amundsen UI are therefore not kept - git is the source of truth.
A source that is not ready is retried for up to RETRY_SECONDS; a domain whose
source still cannot be read is skipped, the others are loaded (exit code 1).
"""
import csv
import glob
import os
import sys
import time
import uuid

import duckdb
import psycopg2
import requests
import yaml
from elasticsearch import Elasticsearch
from neo4j import GraphDatabase
from pyhocon import ConfigFactory

from databuilder.extractor.base_extractor import Extractor
from databuilder.extractor.neo4j_search_data_extractor import Neo4jSearchDataExtractor
from databuilder.job.job import DefaultJob
from databuilder.loader.file_system_elasticsearch_json_loader import FSElasticsearchJSONLoader
from databuilder.loader.file_system_neo4j_csv_loader import FsNeo4jCSVLoader
from databuilder.models.badge import Badge, BadgeMetadata
from databuilder.models.description_metadata import DescriptionMetadata
from databuilder.models.table_metadata import ColumnMetadata, TableMetadata
from databuilder.models.table_owner import TableOwner
from databuilder.publisher.elasticsearch_publisher import ElasticsearchPublisher
from databuilder.publisher.neo4j_csv_publisher import Neo4jCsvPublisher
from databuilder.task.task import DefaultTask
from databuilder.transformer.base_transformer import NoopTransformer

DOMAINS_DIR = os.getenv("DOMAINS_DIR", "/domains")
ANALYTICS_PATH = os.getenv("ANALYTICS_PATH", "/data/analytics.duckdb")
NEO4J_URL = os.getenv("NEO4J_URL", "bolt://amundsen_neo4j:7687")
NEO4J_USER = "neo4j"
NEO4J_PASSWORD = os.environ["NEO4J_PASSWORD"]
ES_HOST = os.getenv("ES_HOST", "amundsen_es")
ANALYST_PASSWORD = os.environ["ANALYST_PASSWORD"]
RETRY_SECONDS = int(os.getenv("RETRY_SECONDS", "90"))
RETRY_DELAY = 5
WORK_DIR = "/tmp/catalog"

# Amundsen's search service (4.x) reads this index alias when it finds no
# index in the newer format - see notes in the README / decisions.
SEARCH_INDEX_ALIAS = "table_search_index"


# ---------------------------------------------------------------------------
# Readers: one per kind of source. Each returns a list of products:
#   {"name", "description", "is_view", "columns": [(name, type, description)]}
# ---------------------------------------------------------------------------

def read_postgres(source: dict, wanted: list) -> list:
    """Views and tables of one schema, with COMMENT ON descriptions.

    Uses its own query because Amundsen's PostgresMetadataExtractor reads
    pg_statio_all_tables, which does not list views - and data products in
    schema dp are views. Catalog tables are readable by every role, so the
    read-only analyst_ro login is enough.
    """
    con = psycopg2.connect(host=source["host"], port=source.get("port", 5432),
                           dbname=source["database"], user="analyst_ro",
                           password=ANALYST_PASSWORD, connect_timeout=10)
    try:
        with con.cursor() as cur:
            cur.execute("""
                SELECT c.relname,
                       c.relkind = 'v'                         AS is_view,
                       obj_description(c.oid, 'pg_class')      AS table_description,
                       a.attname,
                       format_type(a.atttypid, a.atttypmod)    AS column_type,
                       col_description(c.oid, a.attnum)        AS column_description
                FROM pg_class c
                JOIN pg_namespace n ON n.oid = c.relnamespace
                JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
                WHERE n.nspname = %s AND c.relkind IN ('r', 'v', 'm')
                ORDER BY c.relname, a.attnum""", (source["schema"],))
            rows = cur.fetchall()
    finally:
        con.close()
    return group_rows(rows, wanted)


def read_duckdb(source: dict, wanted: list) -> list:
    """Tables and views of one schema of the platform's analytics file."""
    con = duckdb.connect(ANALYTICS_PATH, read_only=True)
    try:
        rows = con.execute("""
            SELECT t.table_name, t.table_type = 'VIEW', t.comment,
                   c.column_name, c.data_type, c.comment
            FROM (SELECT table_name, 'BASE TABLE' AS table_type, comment, schema_name
                    FROM duckdb_tables()
                  UNION ALL
                  SELECT view_name, 'VIEW', comment, schema_name
                    FROM duckdb_views() WHERE NOT internal) t
            JOIN duckdb_columns() c
              ON c.schema_name = t.schema_name AND c.table_name = t.table_name
            WHERE t.schema_name = ?
            ORDER BY t.table_name, c.column_index""", [source["schema"]]).fetchall()
    finally:
        con.close()
    return group_rows(rows, wanted)


def group_rows(rows: list, wanted: list) -> list:
    """(table, is_view, table_desc, column, type, column_desc) rows -> products."""
    products = {}
    for table, is_view, table_desc, column, col_type, col_desc in rows:
        if wanted and table not in wanted:
            continue
        product = products.setdefault(table, {"name": table, "description": table_desc,
                                              "is_view": bool(is_view), "columns": []})
        product["columns"].append((column, col_type, col_desc))
    missing = set(wanted) - set(products)
    if missing:
        raise ValueError(f"not found in the source: {', '.join(sorted(missing))}")
    return list(products.values())


JSON_TYPES = {str: "string", bool: "boolean", int: "integer", float: "number",
              list: "array", dict: "object"}


def read_rest(source: dict, wanted: list) -> list:
    """Columns of a JSON endpoint, inferred from a sample of its records.

    The API publishes no schema of its responses, so field names and JSON
    types are taken from the data (a data contract would make this explicit).
    """
    products = []
    for product in wanted:
        records = requests.get(source["url"] + product["path"], timeout=10).json()
        fields = {}
        for record in records[:200]:
            for key, value in record.items():
                found = JSON_TYPES.get(type(value)) if value is not None else None
                known = fields.get(key)
                if known is None or (known, found) == ("integer", "number"):
                    fields[key] = found
        products.append({"name": product["name"], "description": None, "is_view": False,
                         "columns": [(k, t or "unknown", None) for k, t in fields.items()]})
    return products


def read_csv_files(source: dict, wanted: list, domain_dir: str) -> list:
    """Column names from the header row of each CSV file (CSV has no types)."""
    products = []
    for product in wanted:
        with open(os.path.join(domain_dir, product["file"]), newline="", encoding="utf-8") as f:
            header = next(csv.reader(f))
        products.append({"name": product["name"], "description": None, "is_view": False,
                         "columns": [(column, "string", None) for column in header]})
    return products


# ---------------------------------------------------------------------------
# catalog.yml -> Amundsen records
# ---------------------------------------------------------------------------

SCHEMA_LABEL = {"rest": "api", "csv": "file"}


def with_retries(read):
    """Calls read() until it succeeds or RETRY_SECONDS have passed.

    Compose starts this job right after the domain services (service_started),
    not after they are healthy - so a database may still be starting, or the
    integration job may not have written the DuckDB file yet. Waiting here
    (instead of in depends_on) lets one broken domain be skipped while the
    others are still catalogued.
    """
    deadline = time.time() + RETRY_SECONDS
    while True:
        try:
            return read()
        except Exception as error:
            if time.time() >= deadline:
                raise
            print(f"  not ready yet ({type(error).__name__}), retrying in {RETRY_DELAY} s ...")
            time.sleep(RETRY_DELAY)


def domain_records(path: str) -> list:
    """All Amundsen records (tables, owners, badges, descriptions) of one domain."""
    with open(path, encoding="utf-8") as f:
        spec = yaml.safe_load(f)
    domain, source = spec["domain"], spec["source"]
    kind = source["kind"]
    declared = {p["name"]: p for p in spec.get("products") or []}

    if kind == "postgres":
        read = lambda: read_postgres(source, list(declared))
    elif kind == "duckdb":
        read = lambda: read_duckdb(source, list(declared))
    elif kind == "rest":
        read = lambda: read_rest(source, list(declared.values()))
    elif kind == "csv":
        read = lambda: read_csv_files(source, list(declared.values()), os.path.dirname(path))
    else:
        raise ValueError(f"unknown source kind '{kind}'")
    products = with_retries(read)

    schema = source.get("schema", SCHEMA_LABEL.get(kind, kind))
    # Name shown in the catalogue instead of the schema (optional): two systems of one
    # domain may both publish schema "dp", e.g. "dp" (sales_db) and "warehouse" (sales_dw).
    label = source.get("label", schema)
    records = []
    for product in products:
        extra = declared.get(product["name"], {})
        column_notes = extra.get("columns") or {}
        columns = [ColumnMetadata(name, column_notes.get(name) or description, col_type, i)
                   for i, (name, col_type, description) in enumerate(product["columns"])]
        description = extra.get("description") or product["description"]
        table = TableMetadata(database=kind, cluster=domain, schema=label, name=product["name"],
                              description=description, columns=columns,
                              is_view=product["is_view"], tags=[f"domain-{domain}"])
        key = f"{kind}://{domain}.{label}/{product['name']}"  # Amundsen's table key format
        records.append(table)
        records.append(TableOwner(db_name=kind, cluster=domain, schema=label,
                                  table_name=product["name"], owners=[spec["owner"]]))
        records.append(BadgeMetadata(start_label="Table", start_key=key, badges=[
            Badge("data-product", "data_mesh"),
            Badge(spec.get("type", "source-aligned"), "data_mesh")]))
        access = extra.get("access") or spec.get("access")
        if access:
            records.append(DescriptionMetadata(
                text=access.format(name=product["name"], schema=schema), source="access",
                start_label="Table", start_key=key,
                description_key=f"{key}/_access_description"))
        print(f"  {key}  ({len(columns)} columns)")
    return records


# ---------------------------------------------------------------------------
# Publishing (Neo4j graph, then Elasticsearch index built from the graph)
# ---------------------------------------------------------------------------

class RecordExtractor(Extractor):
    """Hands ready-made records to a databuilder job."""

    def init(self, conf) -> None:
        self._records = iter(conf.get("records"))

    def extract(self):
        return next(self._records, None)

    def get_scope(self) -> str:
        return "extractor.records"


def clear_graph() -> None:
    driver = GraphDatabase.driver(NEO4J_URL, auth=(NEO4J_USER, NEO4J_PASSWORD), encrypted=False)
    with driver.session() as session:
        session.run("MATCH (n) DETACH DELETE n").consume()
    driver.close()


def publish_graph(records: list) -> None:
    conf = ConfigFactory.from_dict({
        "extractor.records.records": records,
        "loader.filesystem_csv_neo4j.node_dir_path": f"{WORK_DIR}/nodes",
        "loader.filesystem_csv_neo4j.relationship_dir_path": f"{WORK_DIR}/relationships",
        "loader.filesystem_csv_neo4j.delete_created_directories": True,
        "publisher.neo4j.node_files_directory": f"{WORK_DIR}/nodes",
        "publisher.neo4j.relation_files_directory": f"{WORK_DIR}/relationships",
        "publisher.neo4j.neo4j_endpoint": NEO4J_URL,
        "publisher.neo4j.neo4j_user": NEO4J_USER,
        "publisher.neo4j.neo4j_password": NEO4J_PASSWORD,
        "publisher.neo4j.neo4j_encrypted": False,
        "publisher.neo4j.job_publish_tag": str(uuid.uuid4()),
    })
    task = DefaultTask(extractor=RecordExtractor(), loader=FsNeo4jCSVLoader(),
                       transformer=NoopTransformer())
    DefaultJob(conf=conf, task=task, publisher=Neo4jCsvPublisher()).launch()


def publish_search_index() -> None:
    data_file = f"{WORK_DIR}/search_data.json"
    conf = ConfigFactory.from_dict({
        "extractor.search_data.entity_type": "table",
        "extractor.search_data.extractor.neo4j.graph_url": NEO4J_URL,
        "extractor.search_data.extractor.neo4j.model_class":
            "databuilder.models.table_elasticsearch_document.TableESDocument",
        "extractor.search_data.extractor.neo4j.neo4j_auth_user": NEO4J_USER,
        "extractor.search_data.extractor.neo4j.neo4j_auth_pw": NEO4J_PASSWORD,
        "extractor.search_data.extractor.neo4j.neo4j_encrypted": False,
        "loader.filesystem.elasticsearch.file_path": data_file,
        "loader.filesystem.elasticsearch.mode": "w",
        "publisher.elasticsearch.file_path": data_file,
        "publisher.elasticsearch.mode": "r",
        "publisher.elasticsearch.client": Elasticsearch([{"host": ES_HOST, "port": 9200}]),
        "publisher.elasticsearch.new_index": f"table_{uuid.uuid4()}",
        "publisher.elasticsearch.doc_type": "table",
        "publisher.elasticsearch.alias": SEARCH_INDEX_ALIAS,
    })
    task = DefaultTask(extractor=Neo4jSearchDataExtractor(), loader=FSElasticsearchJSONLoader(),
                       transformer=NoopTransformer())
    DefaultJob(conf=conf, task=task, publisher=ElasticsearchPublisher()).launch()


def main() -> None:
    os.makedirs(WORK_DIR, exist_ok=True)
    records, failed = [], []
    paths = (glob.glob(os.path.join(DOMAINS_DIR, "*", "catalog.yml"))
             + glob.glob(os.path.join(DOMAINS_DIR, "*", "*", "catalog.yml")))
    for path in sorted(paths):
        print(f"Reading {path} ...")
        try:
            records += domain_records(path)
        except Exception as error:  # one broken domain must not stop the others
            print(f"  SKIPPED: {error}")
            failed.append(path)

    clear_graph()
    publish_graph(records)
    publish_search_index()
    print(f"Done: {sum(isinstance(r, TableMetadata) for r in records)} data products catalogued"
          + (f", {len(failed)} domain(s) skipped" if failed else ""))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
