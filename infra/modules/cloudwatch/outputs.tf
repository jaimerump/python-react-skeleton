output "log_group_name" {
  value = aws_cloudwatch_log_group.ecs.name
}

output "log_group_arn" {
  value = aws_cloudwatch_log_group.ecs.arn
}

output "sns_topic_arn" {
  value = try(aws_sns_topic.alarms[0].arn, null)
}
