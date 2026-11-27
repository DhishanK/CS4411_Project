#!/usr/bin/env bash
set -euo pipefail

# Existing database schema is preserved on every subsequent restart.
if schematool -dbType postgres -info; then
  echo "Existing Hive metastore schema found."
else
  schematool -dbType postgres -initSchema
fi
exec hive --service metastore
