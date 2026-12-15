# The shared ECS log group (always present; the task defs log here) plus prod-only
# alarms + an SNS topic. Alarms key off ALB metrics so there is no cycle with ECS.

resource "aws_cloudwatch_log_group" "ecs" {
  name              = var.log_group_name
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

resource "aws_sns_topic" "alarms" {
  count = var.enable_sns ? 1 : 0
  name  = "${var.name_prefix}-alarms"
  tags  = var.tags
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  count               = var.enable_alarms ? 1 : 0
  alarm_name          = "${var.name_prefix}-alb-5xx"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HTTPCode_ELB_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = 10
  treat_missing_data  = "notBreaching"
  alarm_description   = "ALB is returning 5xx responses"
  dimensions          = { LoadBalancer = var.alb_arn_suffix }
  alarm_actions       = var.enable_sns ? [aws_sns_topic.alarms[0].arn] : []
  ok_actions          = var.enable_sns ? [aws_sns_topic.alarms[0].arn] : []
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "target_latency" {
  count               = var.enable_alarms ? 1 : 0
  alarm_name          = "${var.name_prefix}-target-latency"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "TargetResponseTime"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  extended_statistic  = "p95"
  threshold           = 2
  treat_missing_data  = "notBreaching"
  alarm_description   = "API p95 latency is high"
  dimensions = {
    LoadBalancer = var.alb_arn_suffix
    TargetGroup  = var.target_group_arn_suffix
  }
  alarm_actions = var.enable_sns ? [aws_sns_topic.alarms[0].arn] : []
  ok_actions    = var.enable_sns ? [aws_sns_topic.alarms[0].arn] : []
  tags          = var.tags
}

resource "aws_cloudwatch_dashboard" "this" {
  count          = var.enable_alarms ? 1 : 0
  dashboard_name = var.name_prefix

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "ALB requests + 5xx"
          region = data.aws_region.current.name
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", var.alb_arn_suffix],
            ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", var.alb_arn_suffix],
          ]
          view   = "timeSeries"
          period = 60
        }
      },
    ]
  })
}

data "aws_region" "current" {}
