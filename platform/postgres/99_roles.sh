#!/bin/bash
# =====================================================================
# Platform: shared database roles for every Postgres domain
# ---------------------------------------------------------------------
# Runs once, on the first start of each domain database, after the
# domain's own SQL scripts (hence the "99_" prefix).
# It is a shell script and not plain SQL because the passwords come
# from environment variables, which a .sql file cannot read.
#
#   analyst_ro     read-only login for consumers (integration, contract
#                  tests, Evidence, Superset)
#   web_anon       role used by PostgREST for anonymous API requests
#   authenticator  login used by PostgREST; it then switches to web_anon
#
# All three can read ONLY the "dp" schema (the domain's data products),
# never the internal tables ("public", "dw", "staging").
# =====================================================================

psql -v ON_ERROR_STOP=1 \
     --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
     -v analyst_pw="$ANALYST_PASSWORD" \
     -v auth_pw="$AUTHENTICATOR_PASSWORD" <<'SQL'
CREATE ROLE analyst_ro LOGIN PASSWORD :'analyst_pw';
CREATE ROLE web_anon NOLOGIN;
CREATE ROLE authenticator LOGIN NOINHERIT PASSWORD :'auth_pw';
GRANT web_anon TO authenticator;

GRANT USAGE ON SCHEMA dp TO analyst_ro, web_anon;
GRANT SELECT ON ALL TABLES IN SCHEMA dp TO analyst_ro, web_anon;
-- also views created later (e.g. by the warehouse ETL)
ALTER DEFAULT PRIVILEGES IN SCHEMA dp GRANT SELECT ON TABLES TO analyst_ro, web_anon;
SQL

echo "Roles analyst_ro, web_anon and authenticator created in $POSTGRES_DB."
