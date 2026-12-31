# 한 번만 만들고 계속 두는 것: 예산 알림과 Terraform 전용 역할 (둘 다 무료)
terraform {
  required_version = ">= 1.14"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

variable "account_id" {
  type        = string
  description = "AWS 계정 ID 12자리"

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "terraform.tfvars의 account_id에 숫자 12자리를 넣어 주세요."
  }
}

variable "alert_email" {
  type        = string
  description = "예산 알림을 받을 메일 주소"

  validation {
    condition     = can(regex("^[^@ ]+@[^@ ]+[.][^@ ]+$", var.alert_email))
    error_message = "terraform.tfvars의 alert_email에 메일 주소를 넣어 주세요."
  }
}

provider "aws" {
  region              = "ap-northeast-2"
  allowed_account_ids = [var.account_id]
}

data "aws_caller_identity" "me" {}

# 실제 비용이 1달러(20%)와 5달러(100%)를 넘으면 메일. 자원을 멈추지는 않음
resource "aws_budgets_budget" "monthly" {
  name         = "aws-study-monthly"
  budget_type  = "COST"
  limit_amount = "5"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = toset([20, 100])
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }
}

# Terraform 전용 역할 (= GCP의 서비스 계정 가장)
# aws login 인증은 15분마다 갱신해야 하지만, 이 역할은 1시간 동안 갱신이 필요 없음
# 오래 걸리는 03-eks에서 사용. 지금 로그인한 사용자만 이 역할을 쓸 수 있음
resource "aws_iam_role" "terraform" {
  name                 = "aws-study-terraform"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = data.aws_caller_identity.me.arn }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_admin" {
  role       = aws_iam_role.terraform.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "my_arn" {
  description = "로그인한 사용자. 03-eks의 console_user_arn에 사용"
  value       = data.aws_caller_identity.me.arn
}
