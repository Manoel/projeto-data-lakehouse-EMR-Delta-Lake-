# Variável para o Prefixo do Projeto (Global)
variable "project_prefix" {
  description = "Prefixo único e padronizado para o nome dos recursos na AWS."
  type        = string
  default     = "dataprojetoacoes-manoelrn" # Nome único para garantir a criação do Bucket S3.
}