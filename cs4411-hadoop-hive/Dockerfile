FROM apache/hive:4.0.1

# The official image already includes Hadoop 3.3.6 and Tez 0.10.4.
USER root
ADD https://repo.maven.apache.org/maven2/org/postgresql/postgresql/42.7.3/postgresql-42.7.3.jar /opt/hive/lib/postgresql-42.7.3.jar
RUN chmod 644 /opt/hive/lib/postgresql-42.7.3.jar \
    && mkdir -p /data/namenode /data/datanode /data/yarn/local /data/yarn/logs /opt/project \
    && chown -R hive /data /opt/project \
    && test -d /opt/tez/lib \
    && tar -czf /opt/project/tez-0.10.4.tar.gz -C /opt/tez .

COPY config/core-site.xml config/hdfs-site.xml config/yarn-site.xml config/mapred-site.xml /opt/hadoop/etc/hadoop/
COPY config/hive-site.xml config/tez-site.xml /opt/hive/conf/
COPY scripts/ /opt/project/
RUN chmod -R a+rX /opt/project /opt/hadoop/etc/hadoop /opt/hive/conf

ENV HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop \
    HIVE_CONF_DIR=/opt/hive/conf \
    HADOOP_HOME=/opt/hadoop \
    HADOOP_COMMON_HOME=/opt/hadoop \
    HADOOP_HDFS_HOME=/opt/hadoop \
    HADOOP_YARN_HOME=/opt/hadoop \
    HADOOP_MAPRED_HOME=/opt/hadoop \
    TEZ_HOME=/opt/tez
USER hive
