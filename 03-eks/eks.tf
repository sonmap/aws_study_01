# EKS 클러스터 (= GKE 제어 영역)
resource "aws_iam_role" "cluster" {
  name_prefix = "${local.name}-cluster-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_eks_cluster" "this" {
  name     = local.name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids              = [for s in aws_subnet.node : s.id]
    endpoint_private_access = true
    endpoint_public_access  = true
    public_access_cidrs     = [var.my_ip_cidr] # kubectl은 내 PC에서만 (= 승인된 네트워크)
  }

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # 표준 지원이 끝나면 추가 요금 대신 자동 업그레이드
  upgrade_policy {
    support_type = "STANDARD"
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

# 콘솔에서 파드를 볼 사용자 (선택)
resource "aws_eks_access_entry" "console" {
  count         = var.console_user_arn == null ? 0 : 1
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = var.console_user_arn
}

resource "aws_eks_access_policy_association" "console" {
  count         = var.console_user_arn == null ? 0 : 1
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_eks_access_entry.console[0].principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"

  access_scope {
    type = "cluster"
  }
}

# 관리형 노드 그룹 (= GKE 노드 풀)
resource "aws_iam_role" "node" {
  name_prefix = "${local.name}-node-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "AmazonEKSWorkerNodePolicy",
    "AmazonEKS_CNI_Policy",
    "AmazonEC2ContainerRegistryPullOnly",
  ])
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/${each.value}"
}

resource "aws_eks_node_group" "this" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "default"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = [for s in aws_subnet.node : s.id]
  ami_type        = "AL2023_ARM_64_STANDARD"
  instance_types  = ["t4g.medium"]
  disk_size       = 20

  scaling_config {
    min_size     = 2
    desired_size = 2
    max_size     = 2
  }

  # 노드는 NAT 경로와 권한이 준비된 뒤에 만들고, 삭제할 때는 노드를 먼저 지움
  depends_on = [
    aws_iam_role_policy_attachment.node,
    aws_route.node_nat,
    aws_route_table_association.node,
  ]
}
