# Frontend (SPA) + media buckets. Both fully private with every public-access-block
# flag on; edge access is via CloudFront OAC only (the OAC read bucket policy is
# created in the cloudfront module, which owns the distribution ARN). SSE-S3 (not
# the CMK) so OAC can read objects without KMS grants.

locals {
  frontend_bucket = "${var.name_prefix}-frontend"
  media_bucket    = "${var.name_prefix}-media"
}

resource "aws_s3_bucket" "frontend" {
  bucket = local.frontend_bucket
  tags   = merge(var.tags, { Name = local.frontend_bucket })
}

resource "aws_s3_bucket" "media" {
  bucket = local.media_bucket
  tags   = merge(var.tags, { Name = local.media_bucket })
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = aws_s3_bucket.frontend.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "media" {
  bucket                  = aws_s3_bucket.media.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "media" {
  bucket = aws_s3_bucket.media.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "media" {
  bucket = aws_s3_bucket.media.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Runtime per-tenant buckets: the app can create + use buckets within a name pattern
# (<project>-*-<env>) at runtime, without Terraform managing each one.
data "aws_iam_policy_document" "access" {
  statement {
    sid     = "ManagedBuckets"
    effect  = "Allow"
    actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
    resources = [
      aws_s3_bucket.frontend.arn, "${aws_s3_bucket.frontend.arn}/*",
      aws_s3_bucket.media.arn, "${aws_s3_bucket.media.arn}/*",
    ]
  }

  statement {
    sid    = "RuntimeTenantBuckets"
    effect = "Allow"
    actions = [
      "s3:CreateBucket", "s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
    ]
    resources = [
      "arn:aws:s3:::${var.project}-*-${var.environment}",
      "arn:aws:s3:::${var.project}-*-${var.environment}/*",
    ]
  }
}

resource "aws_iam_policy" "access" {
  name   = "${var.name_prefix}-s3-access"
  policy = data.aws_iam_policy_document.access.json
  tags   = var.tags
}
