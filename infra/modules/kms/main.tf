# A single, deliberately narrow customer-managed key, scoped to the app's own
# token/field encryption. RDS, S3, SQS, Secrets Manager and logs use AWS-managed /
# SSE defaults -- notably S3 uses SSE-S3 so CloudFront OAC can read objects without
# KMS grants. NOTE: no token-encryption code exists in the app yet; this key is
# provisioned per the blueprint and is inert until that feature lands.

resource "aws_kms_key" "this" {
  description             = "${var.name_prefix} app token encryption"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  tags                    = merge(var.tags, { Name = "${var.name_prefix}-app" })
}

resource "aws_kms_alias" "this" {
  name          = "alias/${var.name_prefix}-app"
  target_key_id = aws_kms_key.this.key_id
}

# IAM-policy emitter: attached to the task role so the app can encrypt/decrypt.
data "aws_iam_policy_document" "access" {
  statement {
    effect = "Allow"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey",
    ]
    resources = [aws_kms_key.this.arn]
  }
}

resource "aws_iam_policy" "access" {
  name   = "${var.name_prefix}-kms-access"
  policy = data.aws_iam_policy_document.access.json
  tags   = var.tags
}
