"""Superset settings for the bookstore data mesh (values come from .env).

Superset loads this file automatically because /app/pythonpath is on PYTHONPATH.
"""
import os

# Signs session cookies and encrypts stored connection passwords.
SECRET_KEY = os.environ["SUPERSET_SECRET_KEY"]

# Superset's own metadata (users, charts, dashboards) lives in a dedicated Postgres,
# not in the default SQLite file inside the container.
SQLALCHEMY_DATABASE_URI = (
    f"postgresql+psycopg2://superset:{os.environ['SUPERSET_DB_PASSWORD']}"
    "@superset_db:5432/superset"
)

# Keep result sets small – this is an exploration tool, not an export tool.
ROW_LIMIT = 5000
