output "url" {
  description = "브라우저로 열 주소"
  value       = "http://${aws_lb.web.dns_name}"
}

output "db_page" {
  description = "DB 테스트 페이지 주소"
  value       = "http://${aws_lb.web.dns_name}/db"
}

output "ssh" {
  description = "서버 접속 명령"
  value = {
    for k, i in aws_instance.web :
    k => "aws ec2-instance-connect ssh --instance-id ${i.id} --connection-type eice --os-user ec2-user"
  }
}

output "instance_ids" {
  value = { for k, i in aws_instance.web : k => i.id }
}

output "bucket" {
  value = aws_s3_bucket.lab.id
}

output "db_host" {
  value = aws_db_instance.this.address
}

output "db_password" {
  value     = random_password.db.result
  sensitive = true
}
