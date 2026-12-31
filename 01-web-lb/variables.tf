variable "account_id" {
  type        = string
  description = "AWS 계정 ID 12자리"
}

variable "my_ip_cidr" {
  type        = string
  description = "LB 접속을 허용할 내 공인 IP. 예: 203.0.113.10/32"

  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0)) && endswith(var.my_ip_cidr, "/32")
    error_message = "IP 한 개를 /32로 적어 주세요."
  }
}

variable "region" {
  type    = string
  default = "ap-northeast-2"
}
