output "endpoint" {
  value = aws_db_instance.this.address
}

output "port" {
  value = aws_db_instance.this.port
}

output "db_name" {
  value = aws_db_instance.this.db_name
}

output "username" {
  value = aws_db_instance.this.username
}

# SQLAlchemy/psycopg URL the app reads as APP_DATABASE_URL. Stored in Secrets
# Manager (database_url); never surfaced as a standalone secret.
output "connection_string" {
  value     = "postgresql+psycopg://${var.master_username}:${var.master_password}@${aws_db_instance.this.address}:${aws_db_instance.this.port}/${var.db_name}"
  sensitive = true
}
