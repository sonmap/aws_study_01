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

run "web_lb" {
  assert {
    condition     = length(aws_instance.web) == 2 && length(aws_lb_target_group_attachment.web) == 2
    error_message = "LB에 연결된 서버가 2대여야 합니다."
  }
  assert {
    condition     = [for s in ["a", "c"] : aws_subnet.app[s].cidr_block] == ["10.50.10.0/24", "10.50.11.0/24"]
    error_message = "app 서브넷 대역이 다릅니다."
  }
}

run "wide_ip_is_rejected" {
  command = plan
  variables {
    my_ip_cidr = "0.0.0.0/0"
  }
  expect_failures = [var.my_ip_cidr]
}
