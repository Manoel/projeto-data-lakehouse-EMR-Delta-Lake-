# scripts/bronze_ingest.py
# Objetivo: leitura bruta dos CSVs de ações e gravação em Delta Lake (camada Bronze).

from pyspark.sql import SparkSession
from pyspark.sql.functions import lit, to_date, col, year, month
from datetime import datetime
import argparse

parser = argparse.ArgumentParser()
parser.add_argument("--source-path", required=True)
parser.add_argument("--bronze-path", required=True)
parser.add_argument("--file-source", required=True)
args = parser.parse_args()

spark = SparkSession.builder.appName("bronze_ingest_stocks").getOrCreate()

# Leitura bruta de CSVs com header e inferência de schema
df = (
    spark.read
    .option("header", "true")
    .option("inferSchema", "true")
    .csv(args.source_path)
)

# Normaliza a coluna de data
if "date" in [c.lower() for c in df.columns]:
    df = df.withColumn("date", to_date(col("date")))
elif "timestamp" in [c.lower() for c in df.columns]:
    df = df.withColumn("date", to_date(col("timestamp")))

# Adiciona metadados
df = (
    df.withColumn("load_date", lit(datetime.utcnow().strftime("%Y-%m-%d")))
      .withColumn("file_source", lit(args.file_source))
)

# Cria partições: ano/mês/símbolo
df = (
    df.withColumn("year", year("date"))
      .withColumn("month", month("date"))
)

if "symbol" not in df.columns:
    df = df.withColumn("symbol", lit("UNKNOWN"))

# Salva em formato Delta
(
    df.write.format("delta")
    .mode("overwrite")
    .partitionBy("year", "month", "symbol")
    .save(args.bronze_path)
)
