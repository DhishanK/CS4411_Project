# From Blocks to Queries: Apache Hadoop and Hive on Bike Share Toronto Data

CS 4411/9538 Final Project, Western University (Fall 2026)

**Team:** Bashar Yousef, Dhishan Kandala, Brandon Rushton, Atmiya Patel

This project studies how Apache Hadoop (HDFS and YARN) and Apache Hive store and query large datasets, where that design pays off, and where its overhead costs more than it saves. We built a three-worker Hadoop and Hive cluster with Docker Compose and ran eight experiments (E0 to E7) on six years of Bike Share Toronto ridership data.

- **Final report:** [TODO: link to PDF]
- **Presentation video:** [TODO: link]
- **Data files:** [Google Drive folder](https://drive.google.com/drive/folders/13GaObO52hgaIiVKFx68BxKjR1aMxi451?usp=sharing) (stored outside GitHub because of file size limits)

## Repository structure

```text
cs4411-hadoop-hive/
  Dockerfile            Custom image built on apache/hive:4.0.1
  docker-compose.yml    Cluster layout: NameNode, ResourceManager, 3 workers,
                        HDFS init, PostgreSQL, Hive Metastore, HiveServer2
  config/               core, hdfs, yarn, mapred, hive and tez site files
  scripts/              Startup scripts, HDFS initialization, smoke test,
                        and the data cleaning scripts
  data/                 Sample data and the link to the full data files
  README.md             Detailed cluster setup and troubleshooting guide
```

## Cluster

| Component | Version or setting |
| --- | --- |
| Hadoop (HDFS and YARN) | 3.3.6 |
| Hive | 4.0.1 |
| Tez | 0.10.4 |
| PostgreSQL (Metastore database) | 16 |
| Workers | 3 (each runs a DataNode and a NodeManager) |
| Worker limits | 2 CPUs and 3 GB memory each |
| YARN memory per worker | 2048 MB |
| HDFS block size | 8 MB |
| HDFS replication | 2 |
| Default execution engine | Tez, 1024 MB containers |
| Dead DataNode timeout | About 60 seconds (recheck interval lowered to 15 s) |

All experiments ran on one Windows laptop (6 cores, 16 GB RAM) with Docker Desktop. To keep timings honest, Hive's query results cache, statistics-based answers and fetch-task shortcuts are turned off, so every query runs as a real Tez job on YARN.

This is a lab setup only. HiveServer2 has authentication turned off and all services run as the `hive` user. Do not expose it to a public network.

## Quick start

Requirements: Docker Desktop with Compose v2, at least 16 GB RAM (12 to 13 GB given to Docker) and about 60 GB of free disk.

```bash
git clone https://github.com/DhishanK/CS4411_Project.git
cd CS4411_Project/cs4411-hadoop-hive
docker compose build namenode
docker compose up -d --no-build
docker compose ps -a
```

The `hdfs-init` container should exit with code 0. The first start can take several minutes. Then check the cluster:

```bash
docker compose exec namenode hdfs dfsadmin -report        # 3 live DataNodes
docker compose exec resourcemanager yarn node -list       # 3 NodeManagers
docker compose exec -T hiveserver2 beeline -u jdbc:hive2://localhost:10000/default -n hive -f /opt/project/smoke.sql
```

Web interfaces: NameNode at http://localhost:9870, ResourceManager at http://localhost:8088, and the HiveServer2 web UI at http://localhost:10002. Beeline and other JDBC clients connect to HiveServer2 on port 10000 (`jdbc:hive2://localhost:10000`).

See [cs4411-hadoop-hive/README.md](cs4411-hadoop-hive/README.md) for the full setup guide and troubleshooting.

## Data

| Dataset | Source | Coverage | Rows |
| --- | --- | --- | --- |
| Bike Share Toronto ridership | [City of Toronto Open Data](https://open.toronto.ca/dataset/bike-share-toronto-ridership-data/) | 2019 to 2024 | 25,859,028 trips after cleaning (5,707,001 in 2023) |
| Daily weather (Toronto, climate station 6158355) | [Environment and Climate Change Canada](https://climate.weather.gc.ca/historical_data/search_historic_data_e.html) | 2019 to 2024 | 2,192 days |

### Cleaning the data

Two Python scripts in `cs4411-hadoop-hive/scripts/` turn the raw downloads into clean CSV files. Download the raw files from the [Google Drive folder](https://drive.google.com/drive/folders/13GaObO52hgaIiVKFx68BxKjR1aMxi451?usp=sharing) and place them like this:

```text
cs4411-hadoop-hive/data/raw/bikeshare/bikeshare-ridership-<year>/   (folder of CSVs, or a single bikeshare-ridership-<year>.csv)
cs4411-hadoop-hive/data/raw/weather/en_climate_daily_ON_6158355_<year>_P1D.csv
```

Then run:

```bash
pip install pandas
cd cs4411-hadoop-hive
python scripts/clean_bikeshare.py
python scripts/clean_weather.py
```

**`clean_bikeshare.py`** processes each year from 2019 to 2024 in chunks of 100,000 rows and writes `data/cleaned/bikeshare/trips_<year>.csv`. It:

1. Reads every CSV for the year (some years are split into several files).
2. Standardizes column names (trims spaces, lowercases, replaces spaces with underscores), since the yearly files name their columns differently.
3. Keeps only trip ID, trip duration, start and end station IDs, and start time.
4. Converts trip ID and duration to numbers and parses start times in any of the date formats used across years.
5. Drops trips with any missing, blank or unreadable value.
6. Drops trips with a trip ID or duration of zero or less, or that are not whole numbers.
7. Drops trips whose start time falls outside that file's year.
8. Adds `trip_date`, `trip_year` and `trip_month` from the start time, and renames the duration column to `duration_seconds`.

The script prints the original, cleaned and removed row counts for each year.

**`clean_weather.py`** combines the six yearly weather files into `data/cleaned/weather/weather_2019_2024.csv`. It keeps the date, maximum, minimum and mean temperature, total rain, snow and precipitation, snow on the ground, and maximum wind gust. It converts the values to numbers (blank values stay empty), sorts by date and removes duplicate dates.

Each cleaned trip has `trip_id`, `trip_date`, `trip_year`, `trip_month`, `start_station_id`, `end_station_id` and `duration_seconds`.

### Loading into HDFS

```bash
docker compose cp data/cleaned/bikeshare/. namenode:/tmp/trips/
docker compose cp data/cleaned/weather/. namenode:/tmp/weather/
docker compose exec namenode hdfs dfs -mkdir -p /data/raw/trips /data/raw/weather
docker compose exec namenode bash -c "hdfs dfs -put /tmp/trips/*.csv /data/raw/trips/ && hdfs dfs -put /tmp/weather/*.csv /data/raw/weather/"
docker compose exec namenode hdfs dfs -setrep -w 2 /data/raw
```

### Creating the Hive tables

`scripts/create_tables.sql` creates the `bike_share` database, reads the cleaned CSVs as staging tables, and builds `weather_orc` and `trips_orc` (ORC with Snappy, `trips_orc` partitioned by month):

```bash
docker compose exec -T hiveserver2 beeline -u jdbc:hive2://localhost:10000/default -n hive -f /opt/project/create_tables.sql
```

The last lines of the script check the row counts: 25,859,028 trips in total, 5,707,001 in 2023, and 2,192 weather days. In Beeline, run `USE bike_share;` before the queries and experiments below.

## Baseline queries

All six run on the 2023 trips in `trips_orc`. B6 also joins the weather table.

| Query | Description | SQL |
| --- | --- | --- |
| B1 | Total trips | `SELECT COUNT(*) FROM trips_orc WHERE trip_year = 2023;` |
| B2 | Monthly trip counts | `SELECT trip_month, COUNT(*) FROM trips_orc WHERE trip_year = 2023 GROUP BY trip_month ORDER BY trip_month;` |
| B3 | Average daily duration | `SELECT trip_date, AVG(duration_seconds) FROM trips_orc WHERE trip_year = 2023 GROUP BY trip_date ORDER BY trip_date;` |
| B4 | Top 10 starting stations | `SELECT start_station_id, COUNT(*) AS total_trips FROM trips_orc WHERE trip_year = 2023 GROUP BY start_station_id ORDER BY total_trips DESC LIMIT 10;` |
| B5 | Top 10 routes | `SELECT start_station_id, end_station_id, COUNT(*) AS route_count FROM trips_orc WHERE trip_year = 2023 GROUP BY start_station_id, end_station_id ORDER BY route_count DESC LIMIT 10;` |
| B6 | Monthly weather analysis | `SELECT SUBSTR(t.trip_date, 1, 7) AS trip_month, COUNT(*), AVG(w.mean_temp), AVG(w.total_precip) FROM trips_orc t JOIN weather_orc w ON t.trip_date = w.weather_date WHERE t.trip_year = 2023 GROUP BY SUBSTR(t.trip_date, 1, 7) ORDER BY trip_month;` |

## Experiments

Each experiment changes one factor and keeps everything else at the baseline (ORC, Tez, 2023 data, 1024 MB containers). Timed queries were run three times and we report the median of Beeline's elapsed time, except where noted.

| ID | Factor | Variants | Main result |
| --- | --- | --- | --- |
| E0 | Fixed overhead | COUNT(*) on the 2,192-row weather table vs. B1 on 5.7 million trips | Both took about 9 to 11 s. The first query of a session took 23.9 s because it opens a Tez session. |
| E1 | File format | TEXTFILE, ORC (Snappy), Parquet | ORC used 79% less space than text (47.1 MB vs. 226.0 MB). Query times were about the same (medians 20.6 to 21.5 s). |
| E2 | Table layout | Unpartitioned, by month, by day, by month and bucketed on start station | Month partitions were the best all-round layout. Day partitions took 23.6 s on a station filter, about 2.6 times slower than month partitions. |
| E3 | Execution engine | Tez, MapReduce | Tez median 17.6 s vs. MapReduce 47.6 s, about 2.7 times faster on every run. |
| E4 | Data volume | 1, 3 and 6 years (5.7, 16.9 and 25.9 million trips) | COUNT(*) medians of 10.0, 18.5 and 19.3 s. |
| E5 | Small files | 1,000 small ORC files vs. the same data in 10 files | 2,001 HDFS objects vs. 11. Load took 218.2 s vs. 75.8 s (single run). |
| E6 | Resources | Tez containers of 512 and 1024 MB, with 1 and 2 vcores | 1024 MB medians were about 6 s faster. vcores made no difference, because YARN schedules on memory only in this setup. |
| E7 | Fault tolerance | One worker stopped, then B1 run on the remaining two | 111 of 132 blocks lost one copy but no blocks were lost, and B1 returned the correct 5,707,001 trips. |

### Experiment SQL

**E1, file formats**

```sql
CREATE TABLE e1_trips_text STORED AS TEXTFILE AS
SELECT trip_id, trip_date, trip_year, trip_month, start_station_id, end_station_id, duration_seconds
FROM trips_orc WHERE trip_year = 2023;
CREATE TABLE e1_trips_orc STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY') AS SELECT * FROM e1_trips_text;
CREATE TABLE e1_trips_parquet STORED AS PARQUET AS SELECT * FROM e1_trips_text;
SELECT COUNT(*) FROM e1_trips_text;    -- repeat for e1_trips_orc and e1_trips_parquet
```

Storage: `docker compose exec namenode hdfs dfs -du -s -h /warehouse/tablespace/external/hive/bike_share.db/<table>`

**E2, table layouts** (dynamic partitioning is enabled in hive-site.xml)

```sql
CREATE TABLE e2_trips_monthly (
  trip_id BIGINT, trip_date STRING, start_station_id INT, end_station_id INT, duration_seconds INT)
PARTITIONED BY (trip_month INT) STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY');
INSERT OVERWRITE TABLE e2_trips_monthly PARTITION (trip_month)
SELECT trip_id, trip_date, start_station_id, end_station_id, duration_seconds, trip_month
FROM trips_orc WHERE trip_year = 2023;
-- e2_trips_unpartitioned: no PARTITIONED BY clause
-- e2_trips_daily: PARTITIONED BY (trip_date STRING)
-- e2_trips_monthly_bucketed: PARTITIONED BY (trip_month INT) CLUSTERED BY (start_station_id) INTO 16 BUCKETS

SELECT COUNT(*) FROM <table> WHERE trip_month = 7;
SELECT COUNT(*) FROM <table> WHERE trip_date = '2023-07-15';
SELECT COUNT(*) FROM <table> WHERE start_station_id = 7006;
```

**E3, execution engine**

```sql
SET hive.execution.engine=mr;   -- B1 again, then SET hive.execution.engine=tez;
```

**E4, data volume**

```sql
CREATE TABLE e4_trips_1yr STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY') AS
SELECT trip_id, trip_date, trip_year, trip_month, start_station_id, end_station_id, duration_seconds
FROM trips_orc WHERE trip_year = 2023;
-- e4_trips_3yr: WHERE trip_year BETWEEN 2022 AND 2024
-- e4_trips_6yr: WHERE trip_year BETWEEN 2019 AND 2024
SELECT COUNT(*) FROM e4_trips_1yr;   -- repeat for 3yr and 6yr
```

**E5, small files**

```sql
CREATE TABLE e5_trips_monthly STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY') AS
SELECT trip_id, trip_date, trip_year, trip_month, start_station_id, end_station_id, duration_seconds
FROM trips_orc WHERE trip_year = 2023;

CREATE TABLE e5_trips_smallfiles (
  trip_id BIGINT, trip_date STRING, trip_year INT, trip_month INT,
  start_station_id INT, end_station_id INT, duration_seconds INT)
PARTITIONED BY (file_bucket INT) STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY');
INSERT OVERWRITE TABLE e5_trips_smallfiles PARTITION (file_bucket)
SELECT trip_id, trip_date, trip_year, trip_month, start_station_id, end_station_id, duration_seconds,
       PMOD(HASH(trip_id), 1000) AS file_bucket
FROM trips_orc WHERE trip_year = 2023;
```

Object count: `docker compose exec namenode hdfs dfs -find /warehouse/tablespace/external/hive/bike_share.db/<table>` and count the lines.

**E6, resources** (set in Beeline before running B1)

```sql
SET hive.tez.container.size=512;          -- or 1024
SET tez.task.resource.cpu.vcores=1;       -- or 2
```

**E7, worker failure**

```bash
docker compose exec namenode hdfs dfsadmin -report          # 3 live DataNodes
docker compose stop worker1
docker compose exec namenode hdfs dfsadmin -report          # 2 live DataNodes
docker compose exec namenode hdfs fsck /data/raw/trips      # under-replicated and missing blocks
# run B1 in Beeline
docker compose start worker1
docker compose exec namenode hdfs fsck /data/raw/trips      # back to 0 under-replicated
```

## Limitations

All nodes are containers on one laptop, so they share CPU, memory and disk, and there is no real network between them. Results show relative effects on this setup, not the performance of a real cluster. Most timings are three runs, and E5 and E7 are single runs, so small differences should not be over-read.

## References

- [Apache Hadoop 3.3.6 documentation](https://hadoop.apache.org/docs/r3.3.6/)
- [Apache Hive](https://hive.apache.org/)
- [Apache Tez](https://tez.apache.org/)
- [Apache ORC](https://orc.apache.org/) and [Apache Parquet](https://parquet.apache.org/)
