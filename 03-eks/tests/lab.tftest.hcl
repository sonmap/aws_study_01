# AWS에 접속하지 않는 모의 테스트: terraform test
mock_provider "aws" {
  mock_resource "aws_vpc" {
    defaults = { cidr_block = "10.60.0.0/16" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mock" }
  }
  mock_resource "aws_lb" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-northeast-2:111122223333:loadbalancer/app/lab/1" }
  }
  mock_resource "aws_lb_listener" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-northeast-2:111122223333:listener/app/lab/1/2" }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-northeast-2:111122223333:targetgroup/lab/1" }
  }
  mock_resource "aws_eks_node_group" {
    defaults = {
      resources = [{
        autoscaling_groups              = [{ name = "mock-asg" }]
        remote_access_security_group_id = ""
      }]
    }
  }
}

variables {
  account_id       = "111122223333"
  my_ip_cidr       = "203.0.113.10/32"
  console_user_arn = null
}

run "eks" {
  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].public_access_cidrs == toset(["203.0.113.10/32"])
    error_message = "클러스터 API는 내 IP에서만 열려야 합니다."
  }
  assert {
    condition     = [for s in ["a", "c"] : aws_subnet.node[s].cidr_block] == ["10.60.16.0/20", "10.60.32.0/20"]
    error_message = "노드 서브넷 대역이 다릅니다."
  }
  assert {
    condition     = length(aws_autoscaling_attachment.app) == 2 && length(aws_eks_access_entry.console) == 0
    error_message = "앱 2개가 LB에 연결되어야 합니다."
  }
}

run "node_ports_match_k8s_yaml" {
  assert {
    condition = alltrue([
      for k, v in local.apps : strcontains(file("k8s/${k}.yaml"), "nodePort: ${v.node_port}")
    ])
    error_message = "lb.tf와 k8s YAML의 NodePort가 다릅니다."
  }
}

run "wide_ip_is_rejected" {
  command = plan
  variables {
    my_ip_cidr = "0.0.0.0/0"
  }
  expect_failures = [var.my_ip_cidr]
}
