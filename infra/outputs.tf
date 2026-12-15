# The infra->CI boundary is intentionally thin: only a handful of these need to
# become GitHub secrets (github_actions_role_arn, api_url, cloudfront id). Everything
# else is derivable by convention because the naming is deterministic.

output "github_actions_role_arn" {
  description = "CI deploy role ARN. Paste into the env's AWS_DEPLOY_ROLE_ARN GitHub secret."
  value       = try(module.github_oidc[0].role_arn, null)
}

output "api_url" {
  description = "Base URL the frontend/smoke-tests hit the API at."
  value       = var.enable_cloudfront ? "${module.cloudfront[0].frontend_url}/api" : "http://${module.alb.alb_dns_name}"
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution id (for cache invalidation in the frontend deploy)."
  value       = try(module.cloudfront[0].distribution_id, null)
}

output "frontend_url" {
  description = "Public URL the SPA is served from."
  value       = try(module.cloudfront[0].frontend_url, null)
}

# --- Convention-derived values (hardcoded in deploy workflows as <app>-<env>-*) ---

output "ecr_repository_url" {
  description = "Backend ECR repository URL (docker push target)."
  value       = module.ecr.repository_url
}

output "ecs_cluster" {
  description = "ECS cluster name."
  value       = module.ecs.cluster_name
}

output "ecs_service" {
  description = "API ECS service name."
  value       = module.ecs.service_name
}

output "frontend_bucket" {
  description = "Frontend S3 bucket (s3 sync target)."
  value       = module.s3.frontend_bucket_id
}

output "database_connection_string" {
  description = "Assembled SQLAlchemy URL (also stored in Secrets Manager as database_url)."
  value       = module.rds.connection_string
  sensitive   = true
}

output "deployment_info" {
  description = "Copy-paste deploy commands once the stack is applied."
  value       = <<-EOT
    # Build + push the backend image
    aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${split("/", module.ecr.repository_url)[0]}
    docker build -t ${module.ecr.repository_url}:${var.container_image_tag} .
    docker push ${module.ecr.repository_url}:${var.container_image_tag}

    # Roll the API service (and worker, if enabled)
    aws ecs update-service --cluster ${module.ecs.cluster_name} --service ${module.ecs.service_name} --force-new-deployment --region ${var.aws_region}

    # Ship the frontend
    aws s3 sync ui/dist/ s3://${module.s3.frontend_bucket_id}/ --delete
    ${var.enable_cloudfront ? "aws cloudfront create-invalidation --distribution-id ${module.cloudfront[0].distribution_id} --paths '/*'" : "# (cloudfront disabled)"}
  EOT
}
