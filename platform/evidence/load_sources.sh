#!/bin/sh
# Loads every Evidence source on its own, so one failing source does not stop the others.
# Run by the evidence service (docker-compose.yml) before the dev server starts.

# 1. Wait up to 3 minutes for the platform file built by the integration job.
i=0
until [ -f analytics/analytics.duckdb ] || [ $i -ge 36 ]; do
  echo 'Waiting for analytics.duckdb ...'
  sleep 5
  i=$((i+1))
done

# 2. First start (no manifest yet): list every source with no data. Evidence 40.1.8 crashes
#    ("reading 'length'") when a source skipped by --sources is missing from the manifest,
#    and then only the first source would be visible on the pages.
manifest=.evidence/template/static/data/manifest.json
if [ ! -f "$manifest" ]; then
  mkdir -p "$(dirname "$manifest")"
  entries=$(for s in sources/*/; do printf '"%s":[],' "$(basename "$s")"; done)
  echo "{\"renderedFiles\":{${entries%,}}}" > "$manifest"
fi

# 3. Load the sources one by one.
for s in sources/*/; do
  npx evidence sources --sources "$(basename "$s")" || true
done
