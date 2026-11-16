"""Import Superset dashboards (with their charts, datasets and connections) stored as YAML.

The YAML files come from a dashboard export (Dashboards -> ... -> Export, unzipped).
Superset masks connection passwords in exports, so the analyst_ro password is added here
from the environment. Running it again overwrites the same objects (matched by uuid).
"""
import os
import sys
from pathlib import Path

from superset.app import create_app

ASSETS_DIR = Path(sys.argv[1] if len(sys.argv) > 1 else "/app/dashboards")
MASKED_PASSWORD = "XXXXXXXXXX"

app = create_app()

with app.app_context():
    from superset import security_manager
    from superset.commands.dashboard.importers.dispatcher import ImportDashboardsCommand
    from superset.utils.core import override_user

    # {"databases/Sales.yaml": "<yaml text>", ...} – paths relative to the export folder
    contents = {
        str(path.relative_to(ASSETS_DIR)).replace("\\", "/"): path.read_text(encoding="utf-8")
        for path in ASSETS_DIR.rglob("*.yaml")
    }
    if not contents:
        print(f"  nothing to import in {ASSETS_DIR}")
        sys.exit(0)

    passwords = {
        name: os.environ["ANALYST_PASSWORD"]
        for name, text in contents.items()
        if name.startswith("databases/") and MASKED_PASSWORD in text
    }

    admin = security_manager.find_user(username="admin")
    with override_user(admin):
        ImportDashboardsCommand(contents, passwords=passwords, overwrite=True).run()

    dashboards = [name for name in contents if name.startswith("dashboards/")]
    print(f"  imported {len(dashboards)} dashboard(s) from {ASSETS_DIR}")
