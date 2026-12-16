# Thin SQS-consumer service: same image as the API, different command, no load
# balancer. Reuses the cluster + both IAM roles. deployment_minimum_healthy_percent
# = 100 so a new task is healthy before the old gets SIGTERM (in-flight jobs drain).

locals {
  container_name = "${var.name_prefix}-worker"

  environment = concat(
    [{ name = "APP_ENVIRONMENT", value = var.app_environment }],
    [for k, v in var.extra_environment : { name = k, value = v }],
  )

  secrets = [for env_name, json_key in var.secret_json_keys : {
    name      = env_name
    valueFrom = "${var.secret_arn}:${json_key}::"
  }]
}

resource "aws_ecs_task_definition" "worker" {
  family                   = local.container_name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = tostring(var.cpu)
  memory                   = tostring(var.memory)
  execution_role_arn       = var.execution_role_arn
  task_role_arn            = var.task_role_arn
  tags                     = var.tags

  container_definitions = jsonencode([{
    name        = local.container_name
    image       = "${var.repository_url}:${var.image_tag}"
    essential   = true
    command     = ["python", "-m", "app.worker"]
    environment = local.environment
    secrets     = local.secrets
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "worker"
      }
    }
  }])
}

resource "aws_ecs_service" "worker" {
  name            = local.container_name
  cluster         = var.cluster_arn
  task_definition = aws_ecs_task_definition.worker.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [var.security_group_id]
    assign_public_ip = false
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  lifecycle {
    ignore_changes = [desired_count]
  }

  tags = merge(var.tags, { Name = local.container_name })
}

# --- Backlog autoscaling: scale on messages-per-task, with an age safety-net ---

resource "aws_appautoscaling_target" "worker" {
  count              = var.enable_autoscaling ? 1 : 0
  max_capacity       = var.max_count
  min_capacity       = var.min_count
  resource_id        = "service/${var.cluster_name}/${aws_ecs_service.worker.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "backlog" {
  count              = var.enable_autoscaling ? 1 : 0
  name               = "${var.name_prefix}-worker-backlog"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.worker[0].resource_id
  scalable_dimension = aws_appautoscaling_target.worker[0].scalable_dimension
  service_namespace  = aws_appautoscaling_target.worker[0].service_namespace

  target_tracking_scaling_policy_configuration {
    target_value = var.backlog_target_per_task

    customized_metric_specification {
      metrics {
        id    = "m1"
        label = "Visible messages"
        metric_stat {
          metric {
            namespace   = "AWS/SQS"
            metric_name = "ApproximateNumberOfMessagesVisible"
            dimensions {
              name  = "QueueName"
              value = var.queue_name
            }
          }
          stat = "Average"
        }
        return_data = false
      }
      metrics {
        id    = "m2"
        label = "Running tasks"
        metric_stat {
          metric {
            namespace   = "ECS/ContainerInsights"
            metric_name = "RunningTaskCount"
            dimensions {
              name  = "ClusterName"
              value = var.cluster_name
            }
            dimensions {
              name  = "ServiceName"
              value = aws_ecs_service.worker.name
            }
          }
          stat = "Average"
        }
        return_data = false
      }
      metrics {
        id          = "e1"
        label       = "Backlog per task"
        expression  = "m1 / IF(m2 > 0, m2, 1)"
        return_data = true
      }
    }
  }
}

# Age safety-net: if the oldest message gets old, add capacity regardless of depth.
resource "aws_appautoscaling_policy" "oldest_age" {
  count              = var.enable_autoscaling ? 1 : 0
  name               = "${var.name_prefix}-worker-oldest-age"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.worker[0].resource_id
  scalable_dimension = aws_appautoscaling_target.worker[0].scalable_dimension
  service_namespace  = aws_appautoscaling_target.worker[0].service_namespace

  target_tracking_scaling_policy_configuration {
    target_value = 300

    customized_metric_specification {
      metric_name = "ApproximateAgeOfOldestMessage"
      namespace   = "AWS/SQS"
      statistic   = "Maximum"
      dimensions {
        name  = "QueueName"
        value = var.queue_name
      }
    }
  }
}
