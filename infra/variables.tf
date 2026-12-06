variable "aws_region" {
  description = "AWS region for the registry"
  type        = string
  default     = "us-east-1"
}

variable "repo_name" {
  description = "Name of the ECR repository"
  type        = string
  default     = "notes-api"
}

variable "github_repo" {
  description = "GitHub repository allowed to push, as owner/name"
  type        = string
  default     = "bfailach/devsecops-pipelines"
}
