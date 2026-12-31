# LB를 쿠버네티스가 아니라 Terraform이 만듦. destroy 한 번으로 모두 지워지게 하기 위함
# 요청 흐름: ALB -> 노드의 NodePort -> 파드
locals {
  apps = {
    crm    = { node_port = 30081, priority = 10 }
    portal = { node_port = 30082, priority = 20 }
  }
}

resource "aws_security_group" "alb" {
  name        = "${local.name}-alb"
  description = "Load balancer"
  vpc_id      = aws_vpc.this.id
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_my_pc" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from my PC"
  cidr_ipv4         = var.my_ip_cidr
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

# 노드에는 EKS가 만든 클러스터 보안 그룹이 붙음
resource "aws_vpc_security_group_egress_rule" "alb_to_node" {
  for_each                     = local.apps
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = each.value.node_port
  to_port                      = each.value.node_port
}

resource "aws_vpc_security_group_ingress_rule" "node_from_alb" {
  for_each                     = local.apps
  security_group_id            = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = each.value.node_port
  to_port                      = each.value.node_port
}

resource "aws_lb" "this" {
  name               = "${local.name}-alb"
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [for s in aws_subnet.public : s.id]
  depends_on         = [aws_route.public_internet]
}

resource "aws_lb_target_group" "app" {
  for_each             = local.apps
  name                 = "${local.name}-${each.key}"
  port                 = each.value.node_port
  protocol             = "HTTP"
  vpc_id               = aws_vpc.this.id
  deregistration_delay = 10

  health_check {
    path                = "/${each.key}"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

# 노드가 바뀌어도 자동으로 LB에 등록되도록 노드 그룹의 Auto Scaling 그룹(= MIG)에 연결
resource "aws_autoscaling_attachment" "app" {
  for_each               = local.apps
  autoscaling_group_name = aws_eks_node_group.this.resources[0].autoscaling_groups[0].name
  lb_target_group_arn    = aws_lb_target_group.app[each.key].arn
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/html"
      message_body = "<meta charset=utf-8><h1>EKS lab</h1><p><a href=/crm>/crm</a> <a href=/portal>/portal</a></p>"
      status_code  = "200"
    }
  }
}

# 주소별로 앱을 나눔 (= Ingress 경로 규칙)
resource "aws_lb_listener_rule" "app" {
  for_each     = local.apps
  listener_arn = aws_lb_listener.http.arn
  priority     = each.value.priority

  condition {
    path_pattern {
      values = ["/${each.key}", "/${each.key}/*"]
    }
  }

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app[each.key].arn
  }
}
