# dev (testing): cost-tuned, HA off. The FIRST environment applied, so it creates
# the account-wide OIDC provider.
environment = "dev"
aws_region  = "us-east-1"

# GitHub repo for the OIDC trust subject (set to your org/repo).
github_org  = "your-org"
github_repo = "app"

# Feature flags
enable_waf                  = false
enable_cloudfront           = true
enable_worker               = true
enable_worker_autoscaling   = false
enable_github_oidc          = true
create_github_oidc_provider = true # first env creates the provider
enable_alarm_sns_topic      = false

# Sizing / HA (cost in dev)
az_count              = 2
rds_instance_class    = "db.t3.small"
rds_allocated_storage = 20

api_cpu           = 256
api_memory        = 512
api_desired_count = 1
api_min_count     = 1
api_max_count     = 2

worker_cpu           = 256
worker_memory        = 512
worker_desired_count = 1
worker_min_count     = 1
worker_max_count     = 2
