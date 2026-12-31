# AWS 학습 실습 (Terraform)

GCP 엔지니어가 AWS를 배우기 위한 실습입니다. 서울 리전에 만들고, 확인한 뒤 바로 지워서 비용을 줄입니다.

| 폴더 | 내용 | GCP로 보면 | 시간당 비용(USD) | 만드는 시간 |
|---|---|---|---|---|
| [`00-setup`](00-setup) | 예산 알림, Terraform 전용 역할. **한 번만 만들고 계속 둠** | 예산 알림, 서비스 계정 가장 | 무료 | 1분 |
| [`01-web-lb`](01-web-lb) | VPC, 로드밸런서, 웹 서버 2대, S3 | 외부 LB + VM + GCS | 약 $0.06 | 약 5분 |
| [`02-rds`](02-rds) | 01번 + PostgreSQL과 DB 테스트 페이지 | 01번 + Cloud SQL | 약 $0.09 | 약 10분 |
| [`03-eks`](03-eks) | 쿠버네티스에 CRM·포탈 예제 앱 | GKE + LB + Cloud NAT | 약 $0.30 | 약 15~20분 |

- 비용은 2026년 12월 서울 리전 공개 요금으로 계산했고, 세금과 데이터 전송량은 뺐습니다.
- 01번과 02번의 원본 코드는 실제 AWS에서 만들고 지워 봤습니다. 지금 폴더로 나눈 코드와 `00-setup`, `03-eks`는 모의 테스트까지만 했습니다.
- 각 폴더는 서로 독립이라 필요한 것만 실행하면 됩니다. 01번과 02번은 자원 이름이 같으므로 **한 번에 하나만** 켜세요.
- **실습이 끝나면 반드시 `terraform destroy`를 실행하세요.**

## 준비

리눅스 PC에 Terraform 1.14 이상, AWS CLI 2.32 이상이 필요합니다. 03번은 `kubectl`도 필요합니다.
IAM 사용자에 `AdministratorAccess`, `SignInLocalDevelopmentAccess` 권한이 있어야 합니다. 루트 사용자는 쓰지 않습니다.

```bash
git clone https://github.com/sonmap/aws_study_01.git
cd aws_study_01
aws configure set region ap-northeast-2 --profile signin
```

### 로그인

`login.sh`는 PC 시계를 확인해 맞추고 AWS에 로그인합니다. 시계가 5분 넘게 어긋나면 로그인이 실패합니다.
**실습을 만들거나 지우기 직전에 매번 실행하세요.**

```bash
bash login.sh
export AWS_PROFILE=signin
```

### 00-setup (처음 한 번)

```bash
cd 00-setup
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars      # 계정 ID와 메일 주소 입력
terraform init
terraform apply
cd ..
```

## 01-web-lb: 웹 서버와 로드밸런서

![01-web-lb 구성도](images/01-web-lb.png)

```bash
cd 01-web-lb
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars      # 계정 ID와 내 공인 IP 입력
terraform init
terraform apply
```

`url` 주소를 브라우저에서 열고 새로고침하면 `web-a`와 `web-c`가 번갈아 나옵니다.
서버에는 공인 IP가 없으며, `ssh` 출력에 나온 명령으로 접속합니다.

삭제: `terraform destroy`

## 02-rds: DB 테스트 페이지

![02-rds 구성도](images/02-rds.png)

```bash
cd 02-rds
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
terraform init
terraform apply
```

`db_page` 주소를 열면 서버가 RDS에 방문 기록을 한 줄 쓰고 최근 10건을 보여 줍니다.

![DB 테스트 페이지](images/02-db-page.png)

삭제: `terraform destroy` (DB 데이터도 백업 없이 삭제됩니다)

## 03-eks: 쿠버네티스

![03-eks 구성도](images/03-eks.png)

ALB와 파드 사이에는 `web` 서비스(NodePort)가 있습니다. 아래 그림의 위쪽이 이 실습의 방식이고, 아래쪽은 운영에서 많이 쓰는 방식입니다.

![ALB와 서비스 연결 방식](images/03-eks-service.png)

`00-setup`을 먼저 만들어야 합니다. EKS는 만드는 시간이 길어, 1시간 동안 유지되는 전용 역할로 실행합니다.

**1. 클러스터 만들기**

```bash
cd 03-eks
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
terraform init
terraform apply
```

**2. kubectl 연결**

```bash
$(terraform output -raw kubeconfig_command)
kubectl get nodes -o wide
```

노드 2개가 `Ready`이면 정상입니다.

**3. 예제 앱 올리기**

```bash
kubectl apply -f k8s/
kubectl get pods -A -o wide
terraform output urls
```

1분쯤 뒤 `crm`, `portal` 주소를 브라우저에서 엽니다. 새로고침하면 응답한 파드와 노드 이름이 바뀝니다.

**4. 해 볼 만한 시험**

```bash
kubectl -n crm scale deployment web --replicas=4   # 파드 늘리기
kubectl -n crm delete pod --all                     # 파드를 지워도 자동 복구
kubectl -n crm get pods -o wide
```

**5. 삭제**

`login.sh`로 다시 로그인한 뒤 `terraform destroy`를 실행합니다. 예제 앱은 클러스터와 함께 사라집니다.

`type: LoadBalancer` 서비스, Ingress, PVC를 직접 추가했다면 `destroy` 전에 `kubectl delete`로 먼저 지우세요.
Terraform이 모르는 LB나 디스크가 남아 요금이 나갈 수 있습니다.

## 삭제 확인

모두 비어 있으면 정상입니다. 서버가 `terminated`로 보이는 것은 곧 사라지며 비용이 없습니다.

```bash
export AWS_REGION=ap-northeast-2 AWS_PAGER=""
F="Name=tag:Project,Values=aws-lab"
aws ec2 describe-instances --filters $F --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text
aws elbv2 describe-load-balancers --query 'LoadBalancers[?starts_with(LoadBalancerName,`aws-lab`)].LoadBalancerName' --output text
aws rds describe-db-instances --query 'DBInstances[?starts_with(DBInstanceIdentifier,`aws-lab`)].DBInstanceIdentifier' --output text
aws eks list-clusters --query 'clusters[?starts_with(@,`aws-lab`)]' --output text
aws ec2 describe-nat-gateways --filter $F Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text
aws ec2 describe-addresses --filters $F --query 'Addresses[].PublicIp' --output text
aws ec2 describe-vpcs --filters $F --query 'Vpcs[].VpcId' --output text
```

## 자주 나는 오류

| 오류 | 조치 |
|---|---|
| `No valid credential sources found`, `TOKEN_EXPIRED` | `bash login.sh`를 다시 실행 |
| 03번에서 `AssumeRole` 오류 | `00-setup`을 먼저 apply했는지, 같은 IAM 사용자로 로그인했는지 확인 |
| 페이지가 계속 로딩 중 | `my_ip_cidr`가 지금 공인 IP와 같은지 확인 후 다시 apply |
| 502, 503 | 서버나 파드가 준비 중. 2~3분 뒤 새로고침 |

## 올리면 안 되는 파일

`terraform.tfvars`(계정 ID, IP, 메일)와 `terraform.tfstate`(DB 비밀번호 포함)는 `.gitignore`로 제외했습니다. 강제로 추가하지 마세요.

## 검사

AWS에 접속하지 않는 모의 테스트입니다.

```bash
terraform init && terraform test
```
