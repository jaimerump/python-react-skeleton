output "secret_arn" {
  value = aws_secretsmanager_secret.app.arn
}

output "secret_name" {
  value = aws_secretsmanager_secret.app.name
}

output "read_policy_arn" {
  value = aws_iam_policy.read.arn
}
