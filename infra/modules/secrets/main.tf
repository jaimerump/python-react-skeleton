# One consolidated secret per env holding a JSON blob of all app keys. Hybrid
# population: database_url is Terraform-managed; every other key defaults to "" and
# is filled in manually after apply. ignore_changes protects those operator edits
# so a later Terraform apply never clobbers them.

resource "aws_secretsmanager_secret" "app" {
  name        = "${var.project}/${var.environment}/app-secrets"
  description = "Consolidated application secrets for ${var.name_prefix}"
  tags        = merge(var.tags, { Name = "${var.name_prefix}-app-secrets" })
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id

  secret_string = jsonencode(merge(
    { database_url = var.database_url },
    { for k in var.extra_keys : k => "" },
  ))

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# IAM-policy emitter: attached to the ECS execution role, which reads the secret and
# injects individual JSON keys into the container via valueFrom.
data "aws_iam_policy_document" "read" {
  statement {
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.app.arn]
  }
}

resource "aws_iam_policy" "read" {
  name   = "${var.name_prefix}-secrets-read"
  policy = data.aws_iam_policy_document.read.json
  tags   = var.tags
}
