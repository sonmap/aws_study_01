terraform {
  required_version = ">= 1.14"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id] # 다른 계정이면 실행을 막음

  # 00-setup에서 만든 역할로 실행. EKS 생성 중에 로그인이 만료되지 않게 함
  assume_role {
    role_arn     = local.terraform_role_arn
    session_name = "terraform"
    duration     = "1h"
  }

  default_tags {
    tags = { Project = "aws-lab", ManagedBy = "terraform" }
  }
}
