locals {
  name               = "aws-lab-eks"
  terraform_role_arn = "arn:aws:iam::${var.account_id}:role/aws-study-terraform"
  azs = {
    a = { zone = "${var.region}a", index = 0 }
    c = { zone = "${var.region}c", index = 1 }
  }
}

resource "aws_vpc" "this" {
  cidr_block           = "10.60.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = local.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = local.name }
}

resource "aws_subnet" "public" {
  for_each          = local.azs
  vpc_id            = aws_vpc.this.id
  availability_zone = each.value.zone
  cidr_block        = cidrsubnet(aws_vpc.this.cidr_block, 8, each.value.index) # 10.60.0.0/24, 10.60.1.0/24
  tags              = { Name = "${local.name}-public-${each.key}" }
}

# 노드와 파드가 함께 쓰는 서브넷. GKE와 달리 파드 전용 보조 대역이 없고,
# 파드도 이 서브넷의 IP를 하나씩 쓰므로 넓게 잡음
resource "aws_subnet" "node" {
  for_each          = local.azs
  vpc_id            = aws_vpc.this.id
  availability_zone = each.value.zone
  cidr_block        = cidrsubnet(aws_vpc.this.cidr_block, 4, 1 + each.value.index) # 10.60.16.0/20, 10.60.32.0/20
  tags              = { Name = "${local.name}-node-${each.key}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-public" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# NAT Gateway (= Cloud NAT): 노드가 컨테이너 이미지를 받을 때 필요
# 비용을 줄이려고 a 영역에 1개만 둠. 운영 환경은 영역마다 둠
resource "aws_eip" "nat" {
  domain     = "vpc"
  tags       = { Name = "${local.name}-nat" }
  depends_on = [aws_internet_gateway.this]
}

resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public["a"].id
  tags          = { Name = local.name }
  depends_on    = [aws_route.public_internet, aws_route_table_association.public]
}

resource "aws_route_table" "node" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-node" }
}

resource "aws_route" "node_nat" {
  route_table_id         = aws_route_table.node.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this.id
}

resource "aws_route_table_association" "node" {
  for_each       = aws_subnet.node
  subnet_id      = each.value.id
  route_table_id = aws_route_table.node.id
}

# S3 게이트웨이 (무료): S3 통신이 NAT를 거치지 않아 NAT 처리 요금이 줄어듦
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.node.id]
  tags              = { Name = "${local.name}-s3" }
}
