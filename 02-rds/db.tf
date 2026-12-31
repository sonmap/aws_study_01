# RDS PostgreSQL (= Cloud SQL)
resource "random_password" "db" {
  length  = 24
  special = false
}

resource "aws_db_subnet_group" "this" {
  name_prefix = "${local.name}-"
  subnet_ids  = [for s in aws_subnet.db : s.id]
}

resource "aws_db_instance" "this" {
  identifier_prefix      = "${local.name}-"
  engine                 = "postgres"
  instance_class         = "db.t4g.micro"
  allocated_storage      = 20
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = "lab"
  username               = "labadmin"
  password               = random_password.db.result
  availability_zone      = local.azs["a"].zone
  multi_az               = false
  publicly_accessible    = false
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]

  # 삭제할 때 아무것도 남기지 않는 설정 (실습 전용)
  backup_retention_period  = 0
  skip_final_snapshot      = true
  delete_automated_backups = true
  deletion_protection      = false
  apply_immediately        = true
}

# 서버가 읽을 DB 접속 정보. 실습 버킷은 비공개이고 웹 서버의 IAM 역할만 읽음
# 운영 환경에서는 Secrets Manager 사용 (= Secret Manager)
resource "aws_s3_object" "db_config" {
  bucket                 = aws_s3_bucket.lab.id
  key                    = "app/db.json"
  content_type           = "application/json"
  server_side_encryption = "AES256"
  content = jsonencode({
    host     = aws_db_instance.this.address
    port     = aws_db_instance.this.port
    dbname   = aws_db_instance.this.db_name
    username = aws_db_instance.this.username
    password = random_password.db.result
  })
}
