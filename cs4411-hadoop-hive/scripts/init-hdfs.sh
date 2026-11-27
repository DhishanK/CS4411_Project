#!/usr/bin/env bash
set -euo pipefail

# Wait for all three workers and YARN, rather than just a TCP socket.
ready=0
for ((attempt=1; attempt<=60; attempt++)); do
  if hdfs dfsadmin -report 2>/dev/null | grep -q 'Live datanodes (3):' &&
     yarn node -list 2>/dev/null | grep -Eq 'Total Nodes:[[:space:]]*3'; then
    ready=1
    break
  fi
  sleep 5
done
if [[ "$ready" != 1 ]]; then
  echo "Three HDFS DataNodes and three YARN NodeManagers did not register." >&2
  exit 1
fi
hdfs dfsadmin -safemode wait

hdfs dfs -mkdir -p /apps/tez /data /tmp/hive /user/hive /app-logs \
  /warehouse/tablespace/managed/hive /warehouse/tablespace/external/hive \
  /data/smoke
hdfs dfs -chmod 733 /tmp/hive

# Publish Tez binaries once per HDFS volume for distributed execution.
if ! hdfs dfs -test -e /apps/tez/tez-0.10.4.tar.gz; then
  hdfs dfs -put /opt/project/tez-0.10.4.tar.gz /apps/tez/
fi
if ! hdfs dfs -test -e /data/smoke/sample_trips.csv; then
  hdfs dfs -put /opt/project/sample_trips.csv /data/smoke/
fi

echo "HDFS and YARN initialized."
