# ==============================================================================
# DEFINIÇÃO DAS POLÍTICAS DE CONFIANÇA (NOVO MÉTODO)
# ==============================================================================

# Trust do SERVICE ROLE (EMR com EC2)
data "aws_iam_policy_document" "emr_service_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["elasticmapreduce.amazonaws.com"]
    }
  }
}

# Trust das INSTÂNCIAS EC2 (Instance Profile)
data "aws_iam_policy_document" "emr_ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# ==============================================================================
# AWS MANAGED POLICIES (resolve por NOME para pegar o ARN correto)
# ==============================================================================

data "aws_iam_policy" "emr_service_managed" {
  # Service role do EMR (cluster)
  name = "AmazonElasticMapReduceRole"
}

data "aws_iam_policy" "emr_ec2_managed" {
  # Policy do instance profile/EC2 do EMR
  name = "AmazonElasticMapReduceforEC2Role"
}

# ==============================================================================
# PAPEL 1: EMR SERVICE ROLE
# ==============================================================================

resource "aws_iam_role" "emr_service_role" {
  name               = "${var.project_prefix}-emr-service-role"
  assume_role_policy = data.aws_iam_policy_document.emr_service_assume_role.json
}

resource "aws_iam_role_policy_attachment" "emr_service_policy_attach" {
  role       = aws_iam_role.emr_service_role.name
  policy_arn = data.aws_iam_policy.emr_service_managed.arn
}

# ==============================================================================
# PAPEL 2: EMR EC2 INSTANCE PROFILE
# ==============================================================================

resource "aws_iam_role" "emr_ec2_role" {
  name               = "${var.project_prefix}-emr-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.emr_ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "emr_ec2_policy_attach" {
  role       = aws_iam_role.emr_ec2_role.name
  policy_arn = data.aws_iam_policy.emr_ec2_managed.arn
}

# ==============================================================================
# POLÍTICA CUSTOMIZADA (S3) E INSTANCE PROFILE
# ==============================================================================

resource "aws_iam_policy" "data_lake_s3_policy" {
  name        = "${var.project_prefix}-s3-access-policy"
  description = "Concede acesso de leitura e escrita ao bucket do data lake"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ],
        Resource = [
          "${aws_s3_bucket.data_lake_bucket.arn}/*",
          "${aws_s3_bucket.data_lake_bucket.arn}"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "emr_s3_access_attach" {
  role       = aws_iam_role.emr_ec2_role.name
  policy_arn = aws_iam_policy.data_lake_s3_policy.arn
}

resource "aws_iam_instance_profile" "emr_ec2_instance_profile" {
  name = "${var.project_prefix}-emr-ec2-profile"
  role = aws_iam_role.emr_ec2_role.name
}

# ==============================================================================
# OUTPUTS
# ==============================================================================

output "emr_service_role_arn" {
  description = "ARN do Papel de Serviço do EMR"
  value       = aws_iam_role.emr_service_role.arn
}

output "emr_ec2_instance_profile_arn" {
  description = "ARN do Instance Profile do EMR EC2"
  value       = aws_iam_instance_profile.emr_ec2_instance_profile.arn
}
