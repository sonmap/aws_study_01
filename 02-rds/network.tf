locals {
  name = "aws-lab"
  azs = {
    a = { zone = "${var.region}a", index = 0 }
    c = { zone = "${var.region}c", index = 1 }
  }
}

# VPC: GCP와 달리 리전에 속하고, 서브넷은 가용 영역 하나에 속함
resource "aws_vpc" "this" {
  cidr_block           = "10.50.0.0/16"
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
  cidr_block        = cidrsubnet(aws_vpc.this.cidr_block, 8, each.value.index) # 10.50.0.0/24, 10.50.1.0/24
  tags              = { Name = "${local.name}-public-${each.key}" }
}

resource "aws_subnet" "app" {
  for_each          = local.azs
  vpc_id            = aws_vpc.this.id
  availability_zone = each.value.zone
  cidr_block        = cidrsubnet(aws_vpc.this.cidr_block, 8, 10 + each.value.index)
  tags              = { Name = "${local.name}-app-${each.key}" }
}

resource "aws_subnet" "db" {
  for_each          = local.azs
  vpc_id            = aws_vpc.this.id
  availability_zone = each.value.zone
  cidr_block        = cidrsubnet(aws_vpc.this.cidr_block, 8, 20 + each.value.index)
  tags              = { Name = "${local.name}-db-${each.key}" }
}

# 라우팅 테이블: 외부 경로가 Internet Gateway를 향하면 퍼블릭 서브넷이 됨
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-public" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table" "app" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-app" }
}

resource "aws_route_table" "db" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-db" }
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "app" {
  for_each       = aws_subnet.app
  subnet_id      = each.value.id
  route_table_id = aws_route_table.app.id
}

resource "aws_route_table_association" "db" {
  for_each       = aws_subnet.db
  subnet_id      = each.value.id
  route_table_id = aws_route_table.db.id
}

# S3 게이트웨이 (무료): NAT 없이 S3와 리눅스 패키지 저장소에 접속
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.app.id]
  tags              = { Name = "${local.name}-s3" }
}
