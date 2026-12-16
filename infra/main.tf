# Module wiring. Conditional-count composition: optional modules are gated by a
# single tfvars flag and referenced as module.NAME[0].output. Each module takes
# project/env/tags and (where it touches IAM) returns a scoped policy ARN that the
# root aggregates onto the ECS task role -- least privilege composes automatically.

locals {
  container_port = 8000
  log_group_name = "/ecs/${local.name_prefix}"

  # Prod turns alarms + SNS on automatically; dev can opt in with the flag.
  enable_alarms = local.is_production || var.enable_alarm_sns_topic

  # APP_ENVIRONMENT the containers run with. Production flips the app's own
  # is_production safety validations (e.g. a configured queue requires a DLQ).
  app_environment = local.is_production ? "production" : "development"

  # Non-secret APP_* env shared by the API and worker tasks. AWS creds come from the
  # task role (default chain), so APP_AWS_ENDPOINT_URL stays unset in AWS.
  app_environment_vars = {
    APP_AWS_REGION    = var.aws_region
    APP_SQS_QUEUE_URL = module.sqs.queue_url
    APP_SQS_DLQ_URL   = module.sqs.dlq_url
  }

  # Secret JSON keys mapped into the container as env vars via execution-role valueFrom.
  secret_json_keys = {
    APP_DATABASE_URL = "database_url"
  }
}

# ---------------------------------------------------------------------------
# Network + edge
# ---------------------------------------------------------------------------

module "vpc" {
  source = "./modules/vpc"

  name_prefix          = local.name_prefix
  tags                 = local.tags
  vpc_cidr             = var.vpc_cidr
  azs                  = local.azs
  public_subnet_cidrs  = local.public_subnet_cidrs
  private_subnet_cidrs = local.private_subnet_cidrs
  is_production        = local.is_production
  container_port       = local.container_port
}

module "alb" {
  source = "./modules/alb"

  name_prefix         = local.name_prefix
  tags                = local.tags
  vpc_id              = module.vpc.vpc_id
  public_subnet_ids   = module.vpc.public_subnet_ids
  security_group_id   = module.vpc.alb_security_group_id
  container_port      = local.container_port
  health_check_path   = "/health"
  acm_certificate_arn = var.acm_certificate_arn
}

module "waf" {
  source = "./modules/waf"
  count  = var.enable_waf ? 1 : 0

  name_prefix  = local.name_prefix
  tags         = local.tags
  resource_arn = module.alb.alb_arn
}

module "cloudfront" {
  source = "./modules/cloudfront"
  count  = var.enable_cloudfront ? 1 : 0

  providers = { aws.us_east_1 = aws.us_east_1 }

  name_prefix                          = local.name_prefix
  tags                                 = local.tags
  frontend_bucket_id                   = module.s3.frontend_bucket_id
  frontend_bucket_arn                  = module.s3.frontend_bucket_arn
  frontend_bucket_regional_domain_name = module.s3.frontend_bucket_regional_domain_name
  media_bucket_id                      = module.s3.media_bucket_id
  media_bucket_arn                     = module.s3.media_bucket_arn
  media_bucket_regional_domain_name    = module.s3.media_bucket_regional_domain_name
  alb_dns_name                         = module.alb.alb_dns_name
  acm_certificate_arn                  = var.acm_certificate_arn
}

# ---------------------------------------------------------------------------
# Data + security
# ---------------------------------------------------------------------------

module "rds" {
  source = "./modules/rds"

  name_prefix             = local.name_prefix
  tags                    = local.tags
  private_subnet_ids      = module.vpc.private_subnet_ids
  security_group_id       = module.vpc.rds_security_group_id
  instance_class          = var.rds_instance_class
  allocated_storage       = var.rds_allocated_storage
  db_name                 = var.project
  master_password         = local.database_password
  multi_az                = local.is_production
  backup_retention_period = local.is_production ? 30 : 7
  deletion_protection     = local.is_production
}

module "kms" {
  source = "./modules/kms"

  name_prefix = local.name_prefix
  tags        = local.tags

  # Per the spec the state-bucket/CI ordering pin (module.kms depends_on
  # github_oidc) is intentionally omitted here: our task role aggregates the KMS
  # policy and the OIDC role PassRoles that task role by deterministic name, so a
  # hard dependency would be circular. See docs/architecture/infrastructure.md.
}

module "secrets" {
  source = "./modules/secrets"

  name_prefix  = local.name_prefix
  project      = var.project
  environment  = var.environment
  tags         = local.tags
  database_url = module.rds.connection_string

  # Blanks are filled in by ops after apply; Terraform never clobbers those edits.
  extra_keys = ["openai_api_key"]
}

module "sqs" {
  source = "./modules/sqs"

  name_prefix                = local.name_prefix
  tags                       = local.tags
  visibility_timeout_seconds = 300
  max_receive_count          = 5
}

module "s3" {
  source = "./modules/s3"

  name_prefix = local.name_prefix
  project     = var.project
  environment = var.environment
  tags        = local.tags
}

# ---------------------------------------------------------------------------
# Compute + logging
# ---------------------------------------------------------------------------

module "cloudwatch" {
  source = "./modules/cloudwatch"

  name_prefix             = local.name_prefix
  tags                    = local.tags
  log_group_name          = local.log_group_name
  log_retention_days      = local.is_production ? 90 : 14
  enable_alarms           = local.enable_alarms
  enable_sns              = local.enable_alarms
  alb_arn_suffix          = module.alb.alb_arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
}

module "ecs" {
  source = "./modules/ecs"

  name_prefix        = local.name_prefix
  tags               = local.tags
  aws_region         = var.aws_region
  private_subnet_ids = module.vpc.private_subnet_ids
  security_group_id  = module.vpc.ecs_security_group_id
  repository_url     = module.ecr.repository_url
  image_tag          = var.container_image_tag
  container_port     = local.container_port
  cpu                = var.api_cpu
  memory             = var.api_memory
  desired_count      = var.api_desired_count
  min_count          = var.api_min_count
  max_count          = var.api_max_count
  target_group_arn   = module.alb.target_group_arn
  log_group_name     = module.cloudwatch.log_group_name
  app_environment    = local.app_environment
  extra_environment  = local.app_environment_vars
  secret_arn         = module.secrets.secret_arn
  secret_json_keys   = local.secret_json_keys

  execution_extra_policy_arns = [module.secrets.read_policy_arn]
  additional_task_policy_arns = compact([
    module.sqs.access_policy_arn,
    module.s3.access_policy_arn,
    module.kms.policy_arn,
  ])
}

module "ecs_worker" {
  source = "./modules/ecs-worker"
  count  = var.enable_worker ? 1 : 0

  name_prefix        = local.name_prefix
  tags               = local.tags
  aws_region         = var.aws_region
  cluster_arn        = module.ecs.cluster_arn
  cluster_name       = module.ecs.cluster_name
  private_subnet_ids = module.vpc.private_subnet_ids
  security_group_id  = module.vpc.ecs_security_group_id
  repository_url     = module.ecr.repository_url
  image_tag          = var.container_image_tag
  cpu                = var.worker_cpu
  memory             = var.worker_memory
  desired_count      = var.worker_desired_count
  min_count          = var.worker_min_count
  max_count          = var.worker_max_count
  task_role_arn      = module.ecs.task_role_arn
  execution_role_arn = module.ecs.execution_role_arn
  log_group_name     = module.cloudwatch.log_group_name
  app_environment    = local.app_environment
  extra_environment  = local.app_environment_vars
  secret_arn         = module.secrets.secret_arn
  secret_json_keys   = local.secret_json_keys
  enable_autoscaling = var.enable_worker_autoscaling
  queue_name         = module.sqs.queue_name
}

module "ecr" {
  source = "./modules/ecr"

  name_prefix = local.name_prefix
  tags        = local.tags
  keep_last_n = 20
}

module "eventbridge" {
  source = "./modules/eventbridge"

  name_prefix = local.name_prefix
  tags        = local.tags
  queue_arn   = module.sqs.queue_arn
  queue_url   = module.sqs.queue_url
}

# ---------------------------------------------------------------------------
# CI deploy role (GitHub OIDC)
# ---------------------------------------------------------------------------

module "github_oidc" {
  source = "./modules/github-oidc"
  count  = var.enable_github_oidc ? 1 : 0

  name_prefix          = local.name_prefix
  project              = var.project
  environment          = var.environment
  tags                 = local.tags
  github_org           = var.github_org
  github_repo          = var.github_repo
  create_oidc_provider = var.create_github_oidc_provider
  aws_account_id       = data.aws_caller_identity.current.account_id
  aws_region           = var.aws_region
  ecr_repository_arn   = module.ecr.repository_arn
  frontend_bucket_arn  = module.s3.frontend_bucket_arn
  state_bucket         = "${var.project}-terraform-state"
  state_lock_table     = "${var.project}-terraform-locks"
}
