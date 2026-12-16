# One backend repository. The same image runs the API, worker, and migrations
# (different container commands) -- one image, many entrypoints.

resource "aws_ecr_repository" "this" {
  name                 = "${var.name_prefix}-backend"
  image_tag_mutability = "MUTABLE"
  force_delete         = true
  tags                 = merge(var.tags, { Name = "${var.name_prefix}-backend" })

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire CI e2e-* images after 1 day"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["e2e-"]
          countType     = "sinceImagePushed"
          countUnit     = "days"
          countNumber   = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the last N images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.keep_last_n
        }
        action = { type = "expire" }
      },
    ]
  })
}
