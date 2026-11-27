CREATE DATABASE IF NOT EXISTS cs4411;
USE cs4411;
CREATE EXTERNAL TABLE IF NOT EXISTS smoke_trips (
    trip_id INT,
    start_station STRING,
    end_station STRING
)
ROW FORMAT DELIMITED
FIELDS TERMINATED BY ','
STORED AS TEXTFILE
LOCATION 'hdfs://namenode:8020/data/smoke';

SET hive.execution.engine=tez;
SET hive.query.results.cache.enabled=false;
SET hive.compute.query.using.stats=false;
SET hive.fetch.task.conversion=none;

SELECT start_station, COUNT(*) AS trips
FROM smoke_trips
GROUP BY start_station
ORDER BY start_station;
