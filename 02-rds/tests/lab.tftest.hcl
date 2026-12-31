# AWS에 접속하지 않는 모의 테스트: terraform test
mock_provider "aws" {
  mock_resource "aws_vpc" {
    defaults = { cidr_block = "10.50.0.0/16" }
  }
  mock_resource "aws_lb" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-northeast-2:111122223333:loadbalancer/app/lab/1" }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-northeast-2:111122223333:targetgroup/lab/1" }
  }
}

variables {
  account_id = "111122223333"
  my_ip_cidr = "203.0.113.10/32"
}

run "rds" {
  assert {
    condition     = aws_db_instance.this.publicly_accessible == false && aws_db_instance.this.skip_final_snapshot
    error_message = "RDS는 비공개이고, 삭제할 때 스냅샷을 남기지 않아야 합니다."
  }
  assert {
    condition     = strcontains(aws_instance.web["a"].user_data, "db-page.service")
    error_message = "서버에 DB 테스트 페이지가 있어야 합니다."
  }
}

run "wide_ip_is_rejected" {
  command = plan
  variables {
    my_ip_cidr = "0.0.0.0/0"
  }
  expect_failures = [var.my_ip_cidr]
}
