# scripts/silver_transform.py
# Objetivo: limpeza e validação simples dos dados da camada Bronze.

from pyspark.sql import SparkSession
from pyspark.sql.functions import col
import argparse

parser = argparse.ArgumentParser()
parser.add_argument("--bronze-path", required=True)
parser.add_argument("--silver-path", required=True)
args = parser.parse_args()

spark = SparkSession.builder.appName("silver_transform_stocks").getOrCreate()

df = spark.read.format("delta").load(args.bronze_path)

# Remove registros inválidos
df = df.filter(
    (col("close").isNotNull()) &
    (col("volume").isNotNull()) &
    (col("close") >= 0) &
    (col("volume") >= 0)
)

# Cast para tipos corretos
for n in ["open", "high", "low", "close"]:
    if n in df.columns:
        df = df.withColumn(n, col(n).cast("double"))
if "volume" in df.columns:
    df = df.withColumn("volume", col("volume").cast("long"))

# Salva a camada Silver (Delta)
(
    df.write.format("delta")
    .mode("overwrite")
    .partitionBy("year", "month", "symbol")
    .save(args.silver_path)
)
