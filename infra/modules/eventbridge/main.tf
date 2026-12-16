# Scheduled jobs enqueue SQS (the worker dispatches on job_type) rather than running
# ECS tasks directly -- one schedule block + one handler, no new IAM per job. This
# module provisions the shared scheduler role; add aws_scheduler_schedule resources
# per scheduled job (see the commented example below).

resource "aws_iam_role" "scheduler" {
  name = "${var.name_prefix}-scheduler"
  tags = var.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "send-to-queue"
  role = aws_iam_role.scheduler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["sqs:SendMessage"]
      Resource = [var.queue_arn]
    }]
  })
}

# Example scheduled job -- copy per cadence, set job_type + schedule_expression.
#
# resource "aws_scheduler_schedule" "nightly_cleanup" {
#   name = "${var.name_prefix}-nightly-cleanup"
#   flexible_time_window { mode = "OFF" }
#   schedule_expression = "cron(0 3 * * ? *)"
#   target {
#     arn      = "arn:aws:scheduler:::aws-sdk:sqs:sendMessage"
#     role_arn = aws_iam_role.scheduler.arn
#     input = jsonencode({
#       QueueUrl    = var.queue_url
#       MessageBody = jsonencode({ job_type = "nightly_cleanup" })
#     })
#   }
# }
