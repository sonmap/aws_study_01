# Amazon Linux 2023 최신 이미지 (ARM)
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# IAM 역할 (= VM에 붙이는 서비스 계정): 실습 버킷 읽기만 허용
resource "aws_iam_role" "app" {
  name_prefix = "${local.name}-app-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "app_s3_read" {
  name = "s3-read"
  role = aws_iam_role.app.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "s3:ListBucket", Resource = aws_s3_bucket.lab.arn },
      { Effect = "Allow", Action = "s3:GetObject", Resource = "${aws_s3_bucket.lab.arn}/*" }
    ]
  })
}

resource "aws_iam_instance_profile" "app" {
  name_prefix = "${local.name}-app-"
  role        = aws_iam_role.app.name
}

# 웹 서버 2대: 공인 IP 없음, 영역마다 1대
resource "aws_instance" "web" {
  for_each               = local.azs
  ami                    = data.aws_ssm_parameter.al2023.insecure_value
  instance_type          = "t4g.micro"
  subnet_id              = aws_subnet.app[each.key].id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.app.name

  metadata_options {
    http_tokens = "required"
  }

  # CPU를 많이 써도 추가 요금이 붙지 않게 함
  credit_specification {
    cpu_credits = "standard"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  user_data_replace_on_change = true
  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    server     = "web-${each.key}"
    zone       = each.value.zone
    region     = var.region
    app        = file("${path.module}/app/db_page.py")
    config_url = "s3://${aws_s3_bucket.lab.id}/app/db.json"
  })

  tags = { Name = "${local.name}-web-${each.key}" }

  # 첫 부팅 때 nginx를 받으려면 S3 게이트웨이 경로가 먼저 있어야 함
  depends_on = [aws_vpc_endpoint.s3, aws_route_table_association.app, aws_vpc_security_group_egress_rule.app_all]

  lifecycle {
    ignore_changes = [ami] # 새 이미지가 나와도 실습 중에 서버를 다시 만들지 않음
  }
}

# 공인 IP 없는 서버로 SSH (= IAP TCP 전달, 무료)
resource "aws_ec2_instance_connect_endpoint" "this" {
  subnet_id          = aws_subnet.app["a"].id
  security_group_ids = [aws_security_group.eice.id]
  preserve_client_ip = false
  tags               = { Name = local.name }
}
