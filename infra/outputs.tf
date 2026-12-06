output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "github_role_arn" {
  description = "Put this in the AWS_ROLE_ARN repository variable on GitHub"
  value       = aws_iam_role.github_push.arn
}
