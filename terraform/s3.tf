# 1. Cria o Bucket S3 Principal do Data Lake
resource "aws_s3_bucket" "data_lake_bucket" {
  # Utiliza a variável padronizada para o nome do bucket
  bucket = "${var.project_prefix}-datalake" # Mudamos o nome para refletir apenas a função de Data Lake

  # As tags definidas aqui serão MESCLADAS com as default_tags do provider.
  # Não é necessário repetir as tags globais (Owner, ManagedBy, etc.).
}

# 2. Bloqueia o acesso público (Boa Prática de Segurança)
resource "aws_s3_bucket_public_access_block" "block" {
  bucket = aws_s3_bucket.data_lake_bucket.id
  # ... (restante do bloco inalterado)

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 3. Habilita o versionamento (Boa Prática de Resiliência/Delta Lake)
resource "aws_s3_bucket_versioning" "versioning" {
  bucket = aws_s3_bucket.data_lake_bucket.id
  versioning_configuration {
    status = "Suspended"
  }
}

# 4. Output: Informação útil após a aplicação
output "data_lake_bucket_name" {
  description = "Nome do S3 Bucket criado"
  value       = aws_s3_bucket.data_lake_bucket.bucket
}