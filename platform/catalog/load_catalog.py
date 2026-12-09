"""
Platform: data catalogue loader (Amundsen).

Every data product is described by its domain in one folder:

    domains/<domain>/products/<product>/          (or domains/<domain>/<system>/products/...)
        datacontract.odcs.yaml   ODCS contract: columns, types, descriptions, owner, rules
        dataproduct.yaml         ODPS description: purpose, ports, update frequency, licence

This script is the platform part - it only:
  1. reads every product folder,
  2. turns contract + description into Amundsen records: table, columns with
     types and descriptions, owner, tags, badges (data product, source- or
     consumer-aligned) and two programmatic descriptions ("access" - how to
     reach the product, "product" - status, version, update frequency, rules),
  3. writes them into Amundsen's graph database (Neo4j),
  4. rebuilds Amundsen's search index (Elasticsearch) from the graph.
The platform provides the engine; the domains own the descriptions.

The catalogue does not connect to any domain system: it shows what the
contracts promise, and the contract tests (contract_tests_source / _consumer)
check that the systems keep those promises. A domain that is down therefore
does not disappear from the catalogue.

Every run rebuilds the catalogue from scratch, so it always matches git:
a product folder removed from the repository disappears from Amundsen. Edits
made in the Amundsen UI are not kept - git is the source of truth.
A product folder that cannot be read is skipped, the others are loaded (exit 1).
"""
import glob
import os
import sys
import uuid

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
NEO4J_URL = os.getenv("NEO4J_URL", "bolt://amundsen_neo4j:7687")
NEO4J_USER = "neo4j"
NEO4J_PASSWORD = os.environ["NEO4J_PASSWORD"]
ES_HOST = os.getenv("ES_HOST", "amundsen_es")
WORK_DIR = "/tmp/catalog"
SERVER = "docker"  # the contract server that tells the kind of system

# Amundsen's search service (4.x) reads this index alias when it finds no
# index in the newer format - see notes in the README / decisions.
SEARCH_INDEX_ALIAS = "table_search_index"

# Amundsen "database" (shown as an icon / filter) per kind of server
DATABASE_OF = {"postgres": "postgres", "postgresql": "postgres", "duckdb": "duckdb",
               "api": "rest", "local": "csv"}


# ---------------------------------------------------------------------------
# Product folder (contract + ODPS description) -> Amundsen records
# ---------------------------------------------------------------------------

def product_dirs() -> list:
    patterns = [os.path.join(DOMAINS_DIR, "*", "products", "*"),
                os.path.join(DOMAINS_DIR, "*", "*", "products", "*")]
    return sorted(d for p in patterns for d in glob.glob(p) if os.path.isdir(d))


def load_yaml(path: str):
    with open(path, encoding="utf-8") as f:
        return yaml.safe_load(f)


def access_text(product: dict) -> str:
    """One line per access port of the ODPS description."""
    lines = []
    for port in (product.get("dataAccess") or {}).values():
        name = (port.get("name") or {}).get("en", port.get("outputPortType", ""))
        where = port.get("accessURL") or (port.get("description") or {}).get("en", "")
        docs = port.get("documentationURL") or port.get("specsURL")
        lines.append(f"{name}: {' '.join(where.split())}" + (f" (documentation: {docs})" if docs else ""))
    return "\n".join(lines)


def product_text(details: dict, product: dict, contract: dict) -> str:
    """Status, version, update frequency and the size of the contract."""
    sla = ((product.get("SLA") or {}).get("declarative") or {}).get("default") or {}
    frequency = next((d.get("objective") for d in sla.get("dimensions") or []
                      if d.get("dimension") == "updateFrequency"), None)
    rules = sum(len(o.get("quality") or []) + sum(len(p.get("quality") or [])
                                                  for p in o.get("properties") or [])
                for o in contract.get("schema") or [])
    parts = [details.get("valueProposition", ""),
             f"Status: {details.get('status')}, version {details.get('productVersion')}, "
             f"type: {details.get('type')}.",
             f"Update frequency: {frequency}." if frequency else "",
             f"Data contract {contract.get('id')} v{contract.get('version')} "
             f"(ODCS {contract.get('apiVersion')}) with {rules} quality rules, "
             f"tested by the platform before the data is integrated."]
    return "\n".join(p for p in parts if p)


def column_description(prop: dict):
    text = prop.get("description")
    if prop.get("classification") == "restricted":
        text = f"[restricted - personal data, not copied to analytics] {text or ''}".strip()
    return text


def product_records(folder: str) -> list:
    """All Amundsen records (table, owner, badges, descriptions) of one product."""
    contract = load_yaml(os.path.join(folder, "datacontract.odcs.yaml"))
    product = load_yaml(os.path.join(folder, "dataproduct.yaml"))["product"]
    details = product["details"]["en"]
    server = next(s for s in contract["servers"] if s["server"] == SERVER)
    database = DATABASE_OF.get(server["type"], server["type"])
    domain = contract["domain"]
    # contract id = <domain>.<label>.<name>; the label tells two systems of one domain apart
    # (e.g. "dp" = sales_db, "warehouse" = sales_dw) and the kind of product ("api", "file")
    _, label, _ = contract["id"].split(".", 2)
    owners = [m["username"] for m in (contract.get("team") or {}).get("members") or []]
    alignment = product.get("x-alignment", "source-aligned")
    tags = [f"domain-{domain}"] + [t for t in details.get("tags") or []]

    records = []
    for obj in contract["schema"]:
        name = obj.get("physicalName", obj["name"])
        columns = [ColumnMetadata(p["name"], column_description(p),
                                  p.get("physicalType") or p.get("logicalType") or "unknown", i)
                   for i, p in enumerate(obj.get("properties") or [])]
        # Amundsen's table key database://cluster.schema/table (cluster = domain, schema = label)
        key = f"{database}://{domain}.{label}/{name}"
        records.append(TableMetadata(database=database, cluster=domain, schema=label, name=name,
                                     description=obj.get("description") or details.get("description"),
                                     columns=columns, is_view=obj.get("physicalType") == "view",
                                     tags=tags))
        records.append(TableOwner(db_name=database, cluster=domain, schema=label,
                                  table_name=name, owners=owners))
        records.append(BadgeMetadata(start_label="Table", start_key=key, badges=[
            Badge("data-product", "data_mesh"), Badge(alignment, "data_mesh")]))
        for source, text in (("access", access_text(product)),
                             ("product", product_text(details, product, contract))):
            records.append(DescriptionMetadata(
                text=text, source=source, start_label="Table", start_key=key,
                description_key=f"{key}/_{source}_description"))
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
    for folder in product_dirs():
        print(f"Reading {os.path.relpath(folder, DOMAINS_DIR)} ...")
        try:
            records += product_records(folder)
        except Exception as error:  # one broken product must not stop the others
            print(f"  SKIPPED: {type(error).__name__}: {error}")
            failed.append(folder)

    clear_graph()
    publish_graph(records)
    publish_search_index()
    print(f"Done: {sum(isinstance(r, TableMetadata) for r in records)} data products catalogued"
          + (f", {len(failed)} skipped" if failed else ""))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
