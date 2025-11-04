# 🧠 Projeto: Data Lakehouse – Ações (AWS EMR + S3 + Terraform + PySpark)

## 🎯 Visão Geral
Este projeto implementa uma arquitetura **Data Lakehouse Serverless** na AWS para processar dados financeiros de ações usando o **Amazon EMR (Spark)** e armazená-los em formato **Delta Lake** no **Amazon S3**.  

Toda a infraestrutura é criada com **Terraform (IaC)** e o processamento é realizado com **PySpark**, orquestrado automaticamente via **EMR Steps**.  

---

## 🧩 Requisitos para Execução

### 🧱 Ferramentas locais
| Ferramenta | Versão mínima recomendada | Função |
|-------------|----------------------------|--------|
| **Terraform CLI** | ≥ 1.5.x | Provisionamento da infraestrutura AWS |
| **AWS CLI v2** | ≥ 2.0 | Autenticação e operações S3/EMR |
| **Python** | ≥ 3.10 | Execução local dos scripts PySpark |
| **PySpark** | ≥ 3.4 | Compatível com EMR 6.15.0 (Spark 3.4.1) |
| **boto3** | ≥ 1.28 | Interação Python-AWS (opcional) |
| **Virtualenv** | — | Isolamento de dependências Python |

### ⚙️ Configuração AWS
1. Criar e configurar credenciais AWS locais:
   ```bash
   aws configure
   ```
   Forneça:
   - `AWS Access Key ID`
   - `AWS Secret Access Key`
   - `Default region name`: `us-east-1`
   - `Default output format`: `json`

2. Testar:
   ```bash
   aws sts get-caller-identity
   ```

### 🧰 Ambiente local recomendado
Estrutura:
```
projeto-data-lakehouse-acoes/
├── terraform/
│   ├── main.tf
│   ├── s3.tf
│   ├── iam.tf
│   ├── emr.tf
│   ├── variables.tf
│   ├── versions.tf
│   └── outputs.tf
├── scripts/
│   ├── bronze_ingest.py
│   └── silver_transform.py
└── .venv/
```

Ativar o ambiente virtual:
```bash
python -m venv .venv
source .venv/bin/activate   # Linux / WSL
# ou
.\.venv\Scripts\activate    # Windows PowerShell
```

---

## 🏗️ Arquitetura

```
Terraform  ───>  AWS Infrastructure (S3 + IAM + EMR)
                       │
                       ▼
                 Amazon EMR Cluster
              (Spark 3.4 + Delta Lake)
                       │
                       ▼
         ┌───────────────┬────────────────┐
         │               │                │
     Bronze Layer     Silver Layer     EMR Logs
         │               │                │
 s3://.../bronze/   s3://.../silver/  s3://.../emr-logs/
```

---

## ⚙️ Componentes criados via Terraform

- **S3 Data Lake**  
- **IAM Roles & Policies**  
- **EMR Cluster (Spark 3.4.1)**  
- **Security Group básico e Subnet pública**  
- **Steps PySpark** (`bronze_ingest` e `silver_transform`)

---

## 🧮 Execução

```bash
terraform init
terraform plan -out emr_plan.out
terraform apply "emr_plan.out"
```

Acompanhar no Console EMR → Clusters → Steps.  
Após conclusão, o cluster se encerra automaticamente.  

Verifique os dados:
```bash
aws s3 ls s3://dataprojetoacoes-manoelrn-datalake/bronze/stocks/ --recursive | head
aws s3 ls s3://dataprojetoacoes-manoelrn-datalake/silver/stocks/ --recursive | head
```

---

## ✅ Resultados
- Infra completa provisionada como código (IaC).  
- Pipeline ETL Spark (ingestão → limpeza → Delta Lake).  
- Zero custo contínuo (cluster efêmero).  
- Dados armazenados em camadas governadas Bronze/Silver.  

---

## 🚀 Próximos passos
1. Adicionar **Step Functions / Lambda** para disparo automático ao upload no S3.  
2. Criar **Glue Crawler + Athena** para consultas Delta.  
3. Implementar **camada Gold** com métricas agregadas.  
4. Integrar em CI/CD (GitHub Actions ou GitLab).  
