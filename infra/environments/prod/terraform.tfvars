# prod (live): HA on. The OIDC provider already exists (created by dev), so this env
# only creates its own per-env deploy role.
environment = "prod"
aws_region  = "us-east-1"

# GitHub repo for the OIDC trust subject (set to your org/repo).
github_org  = "your-org"
github_repo = "app"

# Feature flags
enable_waf                  = true
enable_cloudfront           = true
enable_worker               = true
enable_worker_autoscaling   = true
enable_github_oidc          = true
create_github_oidc_provider = false # provider already exists from dev
enable_alarm_sns_topic      = true

# Sizing / HA (resilience in prod)
az_count              = 3
rds_instance_class    = "db.r6g.large"
rds_allocated_storage = 100

api_cpu           = 1024
api_memory        = 2048
api_desired_count = 3
api_min_count     = 2
api_max_count     = 10

worker_cpu           = 512
worker_memory        = 1024
worker_desired_count = 2
worker_min_count     = 1
worker_max_count     = 10
