output "kubeconfig_command" {
  description = "kubectl 연결 명령"
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${aws_eks_cluster.this.name} --role-arn ${local.terraform_role_arn}"
}

output "urls" {
  description = "브라우저로 열 주소"
  value       = { for k, _ in local.apps : k => "http://${aws_lb.this.dns_name}/${k}" }
}
