#############################################
# EMR barato + efêmero para rodar 2 steps
# - Spark apenas
# - Auto-termina quando finaliza os steps
# - Usa scripts no S3: s3://<bucket>/scripts/{bronze_ingest.py,silver_transform.py}
#############################################

# --------- Variáveis (pode mover para variables.tf depois) ----------
variable "emr_release" {
  description = "Versão do EMR (6.x => Spark 3.x)"
  type        = string
  default     = "emr-6.15.0"
}

variable "emr_master_instance_type" {
  description = "Tipo da instância MASTER"
  type        = string
  #   default     = "m5.large"
  default = "m5.xlarge"
}

variable "emr_core_instance_type" {
  description = "Tipo da instância CORE"
  type        = string
  default     = "m5.xlarge"
}

variable "emr_key_name" {
  description = "Par de chaves EC2 (opcional para SSH). Deixe vazio para não usar."
  type        = string
  default     = ""
}

# --------- Rede simples: VPC/Subnet default (bom para DEV) ----------
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default_public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# Garante que a VPC default tenha Internet Gateway associado
# resource "aws_internet_gateway" "default_igw" {
#   vpc_id = data.aws_vpc.default.id
#   tags = {
#     Name = "${var.project_prefix}-default-igw"
#   }
# }

# Route table default com rota pública
# resource "aws_route" "default_internet_access" {
#   route_table_id         = data.aws_vpc.default.main_route_table_id
#   destination_cidr_block = "0.0.0.0/0"
#   gateway_id             = aws_internet_gateway.default_igw.id
# }


# Escolhemos a primeira por simplicidade
locals {
  public_subnet_id = data.aws_subnets.default_public.ids[0]
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# --------- SG fechado (somente tráfego interno da VPC) ---------------
resource "aws_security_group" "emr_sg" {
  name        = "${var.project_prefix}-emr-sg"
  description = "Security Group basico do EMR"
  vpc_id      = data.aws_vpc.default.id

  # Inbound interno (se precisar abrir portas, ajustamos depois)
  ingress {
    description = "Internal VPC"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.default.cidr_block]
  }

  # Liberado para sair (acesso a S3, etc.)
  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Project     = "DataLakeAcoes"
    Environment = "Dev"
    ManagedBy   = "Terraform"
  }
}

# --------- Helper para montar os caminhos dos scripts no S3 ----------
locals {
  scripts_base = "s3://${aws_s3_bucket.data_lake_bucket.id}/scripts"
}

# ----------------------- EMR Cluster ---------------------------------
resource "aws_emr_cluster" "emr" {
  name          = "${var.project_prefix}-emr-spark"
  release_label = var.emr_release
  applications  = ["Spark"] # apenas Spark para reduzir custo

  # Usa os roles já criados no seu iam.tf
  service_role = aws_iam_role.emr_service_role.name
  ec2_attributes {
    instance_profile = aws_iam_instance_profile.emr_ec2_instance_profile.name
    key_name         = var.emr_key_name != "" ? var.emr_key_name : null
    # subnet_id        = data.aws_subnets.default.ids[0]
    subnet_id = local.public_subnet_id
    # additional_master_security_groups = [aws_security_group.emr_sg.id]
    additional_master_security_groups = aws_security_group.emr_sg.id
    # additional_slave_security_groups  = [aws_security_group.emr_sg.id]
    additional_slave_security_groups = aws_security_group.emr_sg.id
  }

  # 1 master + 1 core (mínimo) — discos pequenos (gp3) para baratear
  master_instance_group {
    instance_type  = var.emr_master_instance_type
    instance_count = 1
    # bid_price      = "0.05" # ~5 cents/hora, Spot barato
    ebs_config {
      size                 = 20
      type                 = "gp3"
      volumes_per_instance = 1
    }
  }

  core_instance_group {
    instance_type  = var.emr_core_instance_type
    instance_count = 1
    # bid_price      = "0.05" # idem
    ebs_config {
      size                 = 20
      type                 = "gp3"
      volumes_per_instance = 1
    }
  }

  # Encerra quando acabar os steps (sem cluster ocioso)
  keep_job_flow_alive_when_no_steps = false

  # Não encerra quando acabar os steps (para visualizar os steps executados)
  # keep_job_flow_alive_when_no_steps = true
  auto_termination_policy { idle_timeout = 600 } # 10 min de ociosidade (fallback)

  # Logs no S3 para troubleshooting
  log_uri = "s3://${aws_s3_bucket.data_lake_bucket.id}/emr-logs/"

  # ---- Step 1: Bronze (ingestão CSV -> Delta bronze) ----
  step {
    name              = "bronze_ingest"
    action_on_failure = "CONTINUE"
    hadoop_jar_step {
      jar = "command-runner.jar"
      args = [
        "spark-submit",
        "--deploy-mode", "cluster",

        # Pacotes para Delta Lake e acesso S3
        "--packages", "io.delta:delta-core_2.12:2.4.0,org.apache.hadoop:hadoop-aws:3.3.4",

        # Extensões Delta
        "--conf", "spark.sql.extensions=io.delta.sql.DeltaSparkSessionExtension",
        "--conf", "spark.sql.catalog.spark_catalog=org.apache.spark.sql.delta.catalog.DeltaCatalog",

        "${local.scripts_base}/bronze_ingest.py",
        "--bronze-path", "s3://${aws_s3_bucket.data_lake_bucket.id}/bronze/stocks/",
        "--source-path", "s3://${aws_s3_bucket.data_lake_bucket.id}/data-samples/stocks/",
        "--file-source", "alphavantage"
      ]
    }
  }

  # ---- Step 2: Silver (limpeza/validação -> Delta silver) ----
  step {
    name              = "silver_transform"
    action_on_failure = "TERMINATE_CLUSTER"
    hadoop_jar_step {
      jar = "command-runner.jar"
      args = [
        "spark-submit",
        "--deploy-mode", "cluster",
        "--packages", "io.delta:delta-core_2.12:2.4.0,org.apache.hadoop:hadoop-aws:3.3.4",
        "--conf", "spark.sql.extensions=io.delta.sql.DeltaSparkSessionExtension",
        "--conf", "spark.sql.catalog.spark_catalog=org.apache.spark.sql.delta.catalog.DeltaCatalog",

        "${local.scripts_base}/silver_transform.py",
        "--bronze-path", "s3://${aws_s3_bucket.data_lake_bucket.id}/bronze/stocks/",
        "--silver-path", "s3://${aws_s3_bucket.data_lake_bucket.id}/silver/stocks/"
      ]
    }
  }

  tags = {
    Project     = "DataLakeAcoes"
    Environment = "Dev"
    ManagedBy   = "Terraform"
  }
}

# ---------------------- Outputs úteis --------------------------------
output "emr_cluster_id" {
  description = "ID do cluster EMR criado"
  value       = aws_emr_cluster.emr.id
}
