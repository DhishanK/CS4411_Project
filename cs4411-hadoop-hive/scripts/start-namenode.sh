#!/usr/bin/env bash
set -euo pipefail

# Format only a new, empty volume. Never reformat existing data.
if [[ ! -f /data/namenode/current/VERSION ]]; then
  if [[ -n "$(ls -A /data/namenode)" ]]; then
    echo "NameNode directory is non-empty but has no VERSION; refusing to format." >&2
    exit 1
  fi
  hdfs namenode -format -nonInteractive
fi
exec hdfs namenode
