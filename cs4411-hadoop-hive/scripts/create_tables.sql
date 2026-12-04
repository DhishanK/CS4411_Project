-- Creates the bike_share database and the baseline tables trips_orc and weather_orc
-- from the cleaned CSV files already loaded into HDFS (/data/raw/trips, /data/raw/weather).
-- Run with:
--   docker compose exec -T hiveserver2 beeline -u jdbc:hive2://localhost:10000/default -n hive -f /opt/project/create_tables.sql

CREATE DATABASE IF NOT EXISTS bike_share;
USE bike_share;

-- Staging tables: read the cleaned CSVs in place (header row skipped).
CREATE EXTERNAL TABLE IF NOT EXISTS trips_staging (
    trip_id BIGINT,
    trip_date STRING,
    trip_year INT,
    trip_month INT,
    start_station_id INT,
    end_station_id INT,
    duration_seconds INT
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
STORED AS TEXTFILE
LOCATION '/data/raw/trips'
TBLPROPERTIES ('skip.header.line.count' = '1');

CREATE EXTERNAL TABLE IF NOT EXISTS weather_staging (
    weather_date STRING,
    max_temp DOUBLE,
    min_temp DOUBLE,
    mean_temp DOUBLE,
    total_rain DOUBLE,
    total_snow DOUBLE,
    total_precip DOUBLE,
    snow_on_ground DOUBLE,
    max_wind_gust DOUBLE
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
STORED AS TEXTFILE
LOCATION '/data/raw/weather'
TBLPROPERTIES ('skip.header.line.count' = '1');

-- Baseline tables (ORC, Snappy). trips_orc is partitioned by month.
CREATE TABLE IF NOT EXISTS weather_orc
STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY')
AS SELECT * FROM weather_staging;

CREATE TABLE IF NOT EXISTS trips_orc (
    trip_id BIGINT,
    trip_date STRING,
    trip_year INT,
    start_station_id INT,
    end_station_id INT,
    duration_seconds INT
)
PARTITIONED BY (trip_month INT)
STORED AS ORC TBLPROPERTIES ('orc.compress' = 'SNAPPY');

SET hive.exec.dynamic.partition=true;
SET hive.exec.dynamic.partition.mode=nonstrict;
SET hive.exec.max.dynamic.partitions=1000;

INSERT OVERWRITE TABLE trips_orc PARTITION (trip_month)
SELECT trip_id, trip_date, trip_year, start_station_id, end_station_id,
       duration_seconds, trip_month
FROM trips_staging;

-- Checks (expected: 25,859,028 trips in total, 5,707,001 in 2023, 2,192 weather days)
SELECT COUNT(*) FROM trips_orc;
SELECT COUNT(*) FROM trips_orc WHERE trip_year = 2023;
SELECT COUNT(*) FROM weather_orc;
