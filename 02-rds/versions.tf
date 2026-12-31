terraform {
  required_version = ">= 1.14"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id] # 다른 계정이면 실행을 막음

  default_tags {
    tags = { Project = "aws-lab", ManagedBy = "terraform" }
  }
}
