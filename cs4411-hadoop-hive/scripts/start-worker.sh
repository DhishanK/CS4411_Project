#!/usr/bin/env bash
set -euo pipefail
hdfs datanode &
dn_pid=$!
yarn nodemanager &
nm_pid=$!

# Stopping one worker stops both its storage and processing daemons.
stop_children() {
  kill -TERM "$dn_pid" "$nm_pid" 2>/dev/null || true
  wait "$dn_pid" "$nm_pid" 2>/dev/null || true
}
trap stop_children EXIT
trap 'exit 143' TERM INT
wait -n
