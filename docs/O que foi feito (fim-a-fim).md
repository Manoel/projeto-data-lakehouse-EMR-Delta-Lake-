# O que foi feito (fim-a-fim)

## 1) Infra básica (IaC com Terraform)

- **S3 Data Lake** (`dataprojetoacoes-manoelrn-datalake`)
  - Pastas: `data-samples/`, `bronze/stocks/`, `silver/stocks/`, `scripts/`, `emr-logs/`.
  - Subimos um CSV de exemplo em `data-samples/stocks/`.
- **IAM**
  - `emr_service_role`: papel que o **serviço EMR** assume para operar.
  - `emr_ec2_role` + **Instance Profile**: papel usado pelas **instâncias EC2** do cluster (acesso ao S3, etc.).
  - **Policy S3 customizada**: liberou `Get/Put/Delete/List` no seu bucket para as instâncias do EMR.
- **Rede**
  - Security Group simples (egress liberado).
  - Garantimos que o cluster usasse **subnet pública** com **rota 0.0.0.0/0 → Internet Gateway** (o ponto que travava o bootstrap antes).
- **EMR Cluster**
  - Versão **EMR 6.15.0** (Spark 3.4.1).
  - 1 nó master + 1 core (**m5.xlarge** para compatibilidade em us-east-1).
  - **Logs no S3**: `s3://…/emr-logs/`.
  - Primeiro deixamos `keep_job_flow_alive_when_no_steps = true` (você inspecionou no console). Depois podemos voltar para `false` para ficar efêmero.

## 2) Scripts PySpark (no S3)

- `scripts/bronze_ingest.py`
  - Lê CSVs de `data-samples/stocks/` (com `header` e `inferSchema`).
  - Normaliza **date**, adiciona metadados (`load_date`, `file_source`).
  - Cria colunas de partição `year`, `month`, `symbol`.
  - Grava em **Delta Lake** em `bronze/stocks/` (partitionBy `year/month/symbol`).
- `scripts/silver_transform.py`
  - Lê o **Delta** da Bronze.
  - Faz limpeza/validação básica (nulos, tipos numéricos, não-negativos).
  - Grava **Delta** em `silver/stocks/` (mesmo particionamento).

## 3) Execução e validações

- Subimos o cluster, o EMR executou os **steps** (explico já já).
- Resultado no S3:
  - Em `bronze/stocks/` e `silver/stocks/` você viu **`_delta_log/`** e as **partições** (`year=2024/month=5/symbol=AAPL|MSFT/...`) com arquivos **Parquet**.
- Troubleshooting:
  - O erro inicial (“timeout during bootstrap”) foi rede (rota errada `0.0.0.0/16`). Ajustamos para `0.0.0.0/0` e funcionou.

------

# O que são “steps” no EMR (e como usamos)

No **EMR on EC2**, um **step** é uma **unidade de trabalho** que você agenda para o cluster executar.
 Pense como uma “tarefa” com comando e argumentos. O EMR:

1. cria (ou usa) o cluster,
2. **fila e executa** os steps na ordem,
3. aplica a **política de falha** de cada step,
4. e, dependendo da sua configuração, **encerra** o cluster quando não há mais steps.

### Tipos de step

O mais comum (e que usamos) é o **“Hadoop jar step”** com `command-runner.jar`, que permite rodar:

- `spark-submit` (nosso caso),
- `hive`, `pig`, `bash` scripts, etc.

### Componentes de um step

- **name**: identificador (ex.: `bronze_ingest`).

- **action_on_failure**:

  - `CONTINUE`: se falhar, o cluster segue para o próximo step.
  - `CANCEL_AND_WAIT` / `TERMINATE_CLUSTER`: diferentes estratégias.

- **hadoop_jar_step**:

  - `jar`: usamos `command-runner.jar` (wrapper do EMR para comandos).

  - `args`: a linha de comando real. Exemplo (resumo):

    ```
    spark-submit --deploy-mode cluster \
      --packages io.delta:delta-core_2.12:2.4.0,org.apache.hadoop:hadoop-aws:3.3.4 \
      --conf spark.sql.extensions=io.delta.sql.DeltaSparkSessionExtension \
      --conf spark.sql.catalog.spark_catalog=org.apache.spark.sql.delta.catalog.DeltaCatalog \
      s3://<bucket>/scripts/bronze_ingest.py \
      --bronze-path s3://<bucket>/bronze/stocks/ \
      --source-path s3://<bucket>/data-samples/stocks/ \
      --file-source alphavantage
    ```

### Steps do seu projeto

1. **Step 1 — `bronze_ingest`**
   - Executa `spark-submit` do `bronze_ingest.py`.
   - Lê CSV → escreve **Delta Bronze** particionado.
   - `action_on_failure = CONTINUE` (no nosso template, pra não travar inspeção).
2. **Step 2 — `silver_transform`**
   - Executa `spark-submit` do `silver_transform.py`.
   - Lê Bronze Delta → limpa → escreve **Delta Silver**.
   - `action_on_failure = TERMINATE_CLUSTER` (outra estratégia válida — se falhar, para tudo).

> Esses steps ficam visíveis no **Console EMR → Steps** com o status (Pending/Running/Completed/Failed) e link para **logs** (apontando ao seu `emr-logs/` no S3).

### Por que usar steps?

- **Automação**: você define a pipeline declarativamente (IaC) e o EMR executa.
- **Idempotência**: rodar de novo recria/atualiza as saídas (no nosso caso, `mode("overwrite")`).
- **Ciclo de vida**: com `keep_job_flow_alive_when_no_steps=false`, o cluster **nasce, processa e morre** — custo mínimo.
- **Logs centralizados**: stdout/stderr de cada step no S3.

------

## Como isso se encaixa no Data Lake (Bronze/Silver)

- **Bronze (Raw/landing)**: guarda os dados **quase como vieram**, mas já em **Delta** e **particionados**; adicionamos colunas de **metadado** para lineage (`load_date`, `file_source`).
- **Silver (Validated)**: aplica regras simples de **qualidade** e **normalização**; mantém o mesmo **particionamento** para leitura eficiente (Athena/Spark/Databricks/EMR).

Esse desenho te dá:

- confiabilidade (versionamento do Delta, `_delta_log/`),
- performance (partition pruning por `year/month/symbol`),
- governança (metadados e camadas).