# CS4411 — From Blocks to Queries

## Steps 7 and 8: Hadoop, Hive and Tez cluster

This lab runs the complete three-worker cluster on one laptop. Each worker has
both an HDFS DataNode and a YARN NodeManager, so stopping a worker stops storage
and processing on that node. The production trip and weather datasets are not
included; a tiny test dataset is included to validate the setup first.

| Component | Version / setting |
| --- | --- |
| Hadoop HDFS and YARN | 3.3.6 |
| Hive | 4.0.1 |
| Tez | 0.10.4 |
| PostgreSQL | 16 |
| HDFS workers | 3 |
| HDFS replication | 2 |
| HDFS block size | 8 MiB |
| YARN task memory per worker | 2,048 MiB |
| Worker CPU quota | 2 CPUs each |
| Baseline Tez task memory | 1,024 MiB |
| Tez application master memory | 1,024 MiB |

The official Hive image contains Hadoop and Tez, so no separate host installs
of those tools or Java are necessary. The Dockerfile adds the PostgreSQL JDBC
driver and packages Tez's libraries for distributed execution.

**Local teaching environment only:** Hive uses non-authenticated local-lab
connections, with all services running as the Hive user. The published ports
are bound to localhost; PostgreSQL is not exposed to the host. Do not expose
this stack publicly or use its example database credentials for production.
The project's separate-user security demonstration will require its own
authorization configuration; this baseline is for performance benchmarking.

## 1. Prerequisites

- Docker Desktop with Docker Compose v2 (or Docker Engine and Compose on Linux).
- Recommended: 8 CPU cores, 16 GB RAM or more, at least 60 GB of free disk.
- For Docker Desktop, start with 12–13 GB memory and 6–8 CPUs allocated to Docker.
  The three workers have a 3 GiB Docker memory cap each, which includes their
  Hadoop daemons and their 2 GiB of YARN task memory. Increase Docker's memory
  if services are killed, and close other memory-intensive applications.
- Internet access to download Docker images and the JDBC driver.

On macOS, use Terminal. On Windows, use a WSL Bash terminal. All the commands
below are run from the folder containing docker-compose.yml.

## 2. Extract and inspect

Unzip the archive and open the `cs4411-cluster` folder in VS Code. It contains:

```text
cs4411-cluster/
  Dockerfile
  docker-compose.yml
  config/
    core-site.xml
    hdfs-site.xml
    yarn-site.xml
    mapred-site.xml
    hive-site.xml
    tez-site.xml
  scripts/
    start-namenode.sh
    start-worker.sh
    init-hdfs.sh
    start-metastore.sh
    sample_trips.csv
    smoke.sql
  README.md
```

If you already started the earlier standalone `hive-test` container, stop it
before starting this cluster so port 10000 is available.

```bash
docker --version
docker compose version
docker compose config --quiet
```

## 3. Build the image

```bash
docker pull apache/hive:4.0.1
docker pull postgres:16
docker compose build namenode
```

The single custom image is reused by all Hadoop and Hive services. The first
build may take several minutes. Apple Silicon and Intel hosts can use the
architecture-specific official Hive image; do not force AMD64 unless necessary.

## 4. Start the cluster

```bash
docker compose up -d --no-build
docker compose ps -a
```

Compose starts the master services, three workers, HDFS initialization,
PostgreSQL, the Hive Metastore, and finally HiveServer2.
The `hdfs-init` service should exit with code 0 after initializing HDFS;
this is expected. Allow several minutes for the first startup.

If startup fails, check the specific service's logs:

```bash
docker compose logs --tail=100 namenode
docker compose logs --tail=100 worker1
docker compose logs --tail=100 hdfs-init
docker compose logs --tail=100 metastore
docker compose logs --tail=100 hiveserver2
```

## 5. Verify Hadoop and YARN

```bash
docker compose exec namenode hdfs version
docker compose exec namenode hdfs dfsadmin -report
docker compose exec resourcemanager yarn node -list
docker compose exec namenode hdfs dfs -ls /data/smoke
docker compose exec namenode hdfs fsck /data/smoke -files -blocks -locations
```

Expected: Hadoop 3.3.6, three live DataNodes, three running NodeManagers,
one sample file, and two block replicas.

Open these dashboards in your browser:

- NameNode: http://localhost:9870
- ResourceManager: http://localhost:8088
- HiveServer2: http://localhost:10002

## 6. Execute a distributed Hive query

```bash
docker compose exec hiveserver2 hive --version
docker compose exec -T hiveserver2 beeline -u jdbc:hive2://localhost:10000/default -n hive -f /opt/project/smoke.sql
```

Expected query rows:

| start_station | trips |
| --- | ---: |
| City Hall | 1 |
| Union Station | 2 |

In the ResourceManager web interface, check that a Tez application was
submitted. A successful SELECT 1 alone does not prove distributed processing
is working; this aggregation is the integration test.

To open an interactive Hive shell:

```bash
docker compose exec hiveserver2 beeline -u jdbc:hive2://localhost:10000/default -n hive
```

```sql
USE cs4411;
SHOW TABLES;
SET hive.execution.engine;
SET hive.tez.container.size;
!quit
```

For the MapReduce comparison in E3, try the following in a fresh Beeline
session and verify a MapReduce application in the ResourceManager UI:

```sql
USE cs4411;
SET hive.execution.engine=mr;
SELECT start_station, COUNT(*) FROM smoke_trips GROUP BY start_station;
```

MapReduce is deprecated in Hive 4; the project should document any engine
compatibility issues honestly. Return to Tez for the baseline.

## 7. Understand the configuration files

| File | Purpose |
| --- | --- |
| core-site.xml | Directs Hadoop clients to the NameNode on port 8020 |
| hdfs-site.xml | Block size, replication, data directories, ACL support |
| yarn-site.xml | ResourceManager, two vcores/2 GiB per worker, 512 MiB allocation granularity |
| mapred-site.xml | Runs MapReduce on YARN and sets task resources |
| hive-site.xml | PostgreSQL metadata, HiveServer2, HDFS warehouse, Tez baseline, no result-cache/statistics shortcuts |
| tez-site.xml | Uses real YARN execution and localizes the Tez archive from HDFS |
| docker-compose.yml | Container topology, CPU caps, volumes and startup dependencies |

The configuration uses a lower NameNode heartbeat recheck interval for the
E7 fault-tolerance experiment. Actual dead-node detection and recovery time
must be measured rather than assumed.

## 8. E6 resource experiments

The worker caps are 2 CPUs each by default. To test a different CPU quota,
change all three running workers together:

```bash
docker update --cpus 0.5 $(docker compose ps -q worker1 worker2 worker3)
docker inspect --format '{{.Name}} {{.HostConfig.NanoCpus}}' $(docker compose ps -q worker1 worker2 worker3)
```

Repeat with `--cpus 1` and `--cpus 2`. Keep the dataset, query, memory and
worker count fixed. Restore the baseline after the experiment.

In a fresh Beeline session, vary the Tez task container size while keeping CPU
fixed at 2 per worker:

```sql
SET hive.tez.container.size=512;
SET hive.tez.java.opts=-Xmx384m;
```

For the baseline:

```sql
SET hive.tez.container.size=1024;
SET hive.tez.java.opts=-Xmx768m;
```

Verify the actual allocated task resources in YARN/Tez rather than relying on
the requested setting alone. Keep application-master memory unchanged.

## 9. Start/stop safely

```bash
docker compose stop
docker compose up -d --no-build
```

HDFS blocks, the NameNode metadata and PostgreSQL metadata are stored in named
Docker volumes. Ordinary stop/start and `docker compose down` preserve them.
Do not run `docker compose down -v` or remove the named volumes unless the group
has deliberately chosen to erase the entire cluster's data.

To apply edits to the XML configuration files, rebuild and recreate:

```bash
docker compose build namenode
docker compose up -d --no-build
```

## 10. Next step

After the smoke test works, the data team can upload the cleaned 2023 trip
and weather files to HDFS. Agree on one table schema, then create the text,
ORC and Parquet variants from a shared staging table. Do not place the entire
raw dataset in GitHub; commit the scripts, source links, checksums and results.

## References

- [Apache Hive Docker setup](https://hive.apache.org/docs/latest/admin/setting-up-hive-with-docker/)
- [Apache Hive downloads and version compatibility](https://hive.apache.org/general/downloads/)
- [Hadoop 3.3.6 cluster setup](https://hadoop.apache.org/docs/r3.3.6/hadoop-project-dist/hadoop-common/ClusterSetup.html)
- [Apache Tez deployment](https://tez.apache.org/install.html)
- [Docker Compose startup order](https://docs.docker.com/compose/how-tos/startup-order/)

## Validation status

The XML, YAML, scripts and cross-file settings have been checked statically.
Docker execution requires the group's laptop: complete steps 3–6 before
treating the configuration as a verified benchmark environment.
