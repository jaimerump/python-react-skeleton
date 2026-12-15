# Primary jobs queue + its dead-letter queue (redrive). The worker consumes the
# primary; non-retryable failures are sent to the DLQ. In production the app refuses
# to run a configured queue without a DLQ, so both are always provisioned here.

resource "aws_sqs_queue" "dlq" {
  name                      = "${var.name_prefix}-jobs-dlq"
  message_retention_seconds = 1209600 # 14 days
  tags                      = merge(var.tags, { Name = "${var.name_prefix}-jobs-dlq" })
}

resource "aws_sqs_queue" "main" {
  name                       = "${var.name_prefix}-jobs"
  visibility_timeout_seconds = var.visibility_timeout_seconds
  message_retention_seconds  = 345600 # 4 days
  tags                       = merge(var.tags, { Name = "${var.name_prefix}-jobs" })

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.max_receive_count
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.main.arn]
  })
}

# IAM-policy emitter: the app's task role attaches this to enqueue + consume.
data "aws_iam_policy_document" "access" {
  statement {
    effect = "Allow"
    actions = [
      "sqs:SendMessage",
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
      "sqs:GetQueueUrl",
    ]
    resources = [aws_sqs_queue.main.arn, aws_sqs_queue.dlq.arn]
  }
}

resource "aws_iam_policy" "access" {
  name   = "${var.name_prefix}-sqs-access"
  policy = data.aws_iam_policy_document.access.json
  tags   = var.tags
}
