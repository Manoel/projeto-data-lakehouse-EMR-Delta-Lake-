# Define o provedor AWS e as versões necessárias
terraform {
  required_version = ">= 1.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Configurações globais do provedor AWS
provider "aws" {
  region = "us-east-1" # Escolha uma região da AWS.

  # BOAS PRÁTICAS: TAGS PADRÃO PARA GOVERNANÇA E CUSTO
  default_tags {
    tags = {
      Owner       = "manoelrn" # Seu nome (ou time) para rastreabilidade de custo
      ManagedBy   = "Terraform"
      Project     = "DataLakeAcoes"
      Environment = "Dev"
    }
  }
}