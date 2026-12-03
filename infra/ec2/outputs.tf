output "instance_id" {
  value = aws_instance.this.id
}

output "name" {
  value = var.name
}

output "aws_profile" {
  value = var.aws_profile
}

output "region" {
  value = var.region
}

output "access" {
  value = var.access
}

output "user" {
  value = var.user
}
