# Full Stack App on AWS EKS

A full-stack CRUD application for managing products, deployed on AWS Kubernetes (EKS). The app is intentionally simple — the focus is on the full infrastructure journey from local Docker to production AWS.

## Tech Stack

| Layer | Technology |
|---|---|
| Backend | Go + Gin |
| Frontend | React + Vite + Nginx |
| Database | AWS RDS MySQL |
| Containers | Docker + AWS ECR |
| Orchestration | Kubernetes on AWS EKS |
| Networking | AWS VPC + ALB |

## Architecture

```
Browser
  │
  ▼
AWS ALB (public entry point)
  ├── /        → Frontend pods (React + Nginx)
  └── /api/*   → Backend pods (Go + Gin)
                       │
                       ▼
                 AWS RDS MySQL (private subnet)
```

---

## Prerequisites

Make sure you have these installed:

```bash
# AWS CLI
aws --version

# eksctl
eksctl version

# kubectl
kubectl version --client

# Docker
docker --version

# Helm
helm version
```

Configure AWS credentials:
```bash
aws configure
# Enter your Access Key ID, Secret Access Key, region: ca-central-1
```

---

## Run Locally with Docker Compose

The fastest way to see the app running locally.

```bash
# Clone the repo
git clone https://github.com/Kamalesh-suresh/K8S-fullstack.git
cd K8S-fullstack

# Start all 3 services (frontend + backend + MySQL)
docker compose up --build
```

| Service | URL |
|---|---|
| Frontend | http://localhost:5174 |
| Backend API | http://localhost:8081/api/products |

```bash
# Stop everything
docker compose down

# Stop and wipe database
docker compose down -v
```

---

## Deploy to AWS EKS

### Step 1 — Push images to ECR

```bash
# Authenticate Docker to ECR
aws ecr get-login-password --region ca-central-1 | \
  docker login --username AWS --password-stdin \
  <your-account-id>.dkr.ecr.ca-central-1.amazonaws.com

# Create ECR repositories
aws ecr create-repository --repository-name pt-43-backend  --region ca-central-1
aws ecr create-repository --repository-name pt-43-frontend --region ca-central-1

# Build and push backend
docker build -t pt-43-backend:v1 ./backend
docker tag pt-43-backend:v1 <your-account-id>.dkr.ecr.ca-central-1.amazonaws.com/pt-43-backend:v1
docker push <your-account-id>.dkr.ecr.ca-central-1.amazonaws.com/pt-43-backend:v1

# Build and push frontend (use /api as relative URL — works with any ALB)
docker build --build-arg VITE_API_URL=/api -t pt-43-frontend:v1 ./frontend
docker tag pt-43-frontend:v1 <your-account-id>.dkr.ecr.ca-central-1.amazonaws.com/pt-43-frontend:v1
docker push <your-account-id>.dkr.ecr.ca-central-1.amazonaws.com/pt-43-frontend:v1
```

Update the image URLs in [k8s/backend-deployment.yaml](k8s/backend-deployment.yaml) and [k8s/frontend-deployment.yaml](k8s/frontend-deployment.yaml) to point to your ECR.

### Step 2 — Create the EKS cluster

```bash
eksctl create cluster -f eksctl-config.yaml
# Takes ~13-15 minutes
```

Verify:
```bash
kubectl get nodes
# Should show 2 nodes in Ready state
```

### Step 3 — Install AWS Load Balancer Controller

```bash
# Associate OIDC provider
eksctl utils associate-iam-oidc-provider \
  --region ca-central-1 --cluster pt43-eks --approve

# Download IAM policy
curl -o /tmp/lbc-iam-policy.json \
  https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v2.11.0/docs/install/iam_policy.json

# Create IAM policy
aws iam create-policy \
  --policy-name AWSLoadBalancerControllerIAMPolicy \
  --policy-document file:///tmp/lbc-iam-policy.json

# Create IAM service account
eksctl create iamserviceaccount \
  --cluster pt43-eks \
  --namespace kube-system \
  --name aws-load-balancer-controller \
  --attach-policy-arn arn:aws:iam::<your-account-id>:policy/AWSLoadBalancerControllerIAMPolicy \
  --override-existing-serviceaccounts \
  --region ca-central-1 \
  --approve

# Install via Helm
helm repo add eks https://aws.github.io/eks-charts && helm repo update

VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
  --query 'Vpcs[0].VpcId' --output text --region ca-central-1)

helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=pt43-eks \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set region=ca-central-1 \
  --set vpcId=$VPC_ID
```

### Step 4 — Create RDS MySQL

```bash
# Get VPC and node security group
VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
  --query 'Vpcs[0].VpcId' --output text --region ca-central-1)

NODE_SG=$(aws ec2 describe-security-groups \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
            "Name=group-name,Values=*ClusterSharedNodeSecurityGroup*" \
  --query 'SecurityGroups[0].GroupId' --output text --region ca-central-1)

# Create RDS security group
RDS_SG=$(aws ec2 create-security-group \
  --group-name pt43-rds-sg \
  --description "RDS MySQL access from EKS" \
  --vpc-id $VPC_ID --region ca-central-1 \
  --query 'GroupId' --output text)

aws ec2 authorize-security-group-ingress \
  --group-id $RDS_SG --protocol tcp --port 3306 \
  --source-group $NODE_SG --region ca-central-1

# Create subnet group
PRIVATE_SUBNETS=$(aws ec2 describe-subnets \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
            "Name=mapPublicIpOnLaunch,Values=false" \
  --query 'Subnets[*].SubnetId' --output text --region ca-central-1)

aws rds create-db-subnet-group \
  --db-subnet-group-name pt43-rds-subnet-group \
  --db-subnet-group-description "Private subnets for RDS" \
  --subnet-ids $PRIVATE_SUBNETS --region ca-central-1

# Create RDS instance
aws rds create-db-instance \
  --db-instance-identifier pt43-mysql \
  --db-instance-class db.t3.micro \
  --engine mysql --engine-version 8.0 \
  --master-username root --master-user-password password \
  --db-name appdb \
  --db-subnet-group-name pt43-rds-subnet-group \
  --vpc-security-group-ids $RDS_SG \
  --no-publicly-accessible \
  --allocated-storage 20 --storage-type gp2 \
  --no-multi-az --backup-retention-period 0 \
  --region ca-central-1

# Wait for RDS (~5-10 min)
aws rds wait db-instance-available \
  --db-instance-identifier pt43-mysql --region ca-central-1

# Get RDS endpoint
aws rds describe-db-instances \
  --db-instance-identifier pt43-mysql \
  --query 'DBInstances[0].Endpoint.Address' --output text --region ca-central-1
```

Update `DB_HOST` in [k8s/configmap.yaml](k8s/configmap.yaml) with the RDS endpoint.

### Step 5 — Deploy to Kubernetes

```bash
kubectl apply -f k8s/

# Verify pods are running
kubectl get pods

# Get the public URL (~2 min for ALB to provision)
kubectl get ingress
```

Open the ADDRESS shown in your browser.

---

## API Endpoints

| Method | Endpoint | Description |
|---|---|---|
| GET | `/api/products` | List all products |
| GET | `/api/products/:id` | Get one product |
| POST | `/api/products` | Create a product |
| PUT | `/api/products/:id` | Update a product |
| DELETE | `/api/products/:id` | Delete a product |

**Example:**
```bash
# List products
curl http://<alb-url>/api/products

# Create a product
curl -X POST http://<alb-url>/api/products \
  -H "Content-Type: application/json" \
  -d '{"name":"Chair","price":49.99}'
```

---

## Start / Stop for Demo

Two scripts are included to manage cost. The cluster costs ~$6/day when running.

**Shut everything down (zero cost):**
```bash
./delete-all.sh
```

**Bring everything back for demo:**
```bash
./recreate-all.sh
```
Prints the live URL at the end. Takes ~25-30 minutes.

---

## Project Structure

```
├── backend/                  # Go + Gin REST API
│   ├── main.go
│   ├── db/db.go              # MySQL connection
│   ├── models/product.go     # Product struct
│   ├── handlers/product.go   # CRUD handlers
│   └── Dockerfile
├── frontend/                 # React + Vite
│   ├── src/
│   │   ├── api/products.js   # All API calls
│   │   └── pages/            # List, Create, Edit pages
│   └── Dockerfile
├── k8s/                      # Kubernetes manifests
│   ├── configmap.yaml
│   ├── secret.yaml
│   ├── backend-deployment.yaml
│   ├── backend-service.yaml
│   ├── frontend-deployment.yaml
│   ├── frontend-service.yaml
│   └── ingress.yaml
├── eksctl-config.yaml        # EKS cluster definition
├── docker-compose.yml        # Local development
├── delete-all.sh             # Tear down all AWS resources
└── recreate-all.sh           # Recreate all AWS resources
```

---

## Cost Warning

This project uses paid AWS services. Approximate costs when running:

| Resource | Cost |
|---|---|
| EKS control plane | $0.10/hr |
| 2× t3.medium nodes | $0.08/hr |
| RDS db.t3.micro | $0.017/hr |
| ALB | $0.022/hr |
| NAT Gateway | $0.045/hr |
| **Total** | **~$0.26/hr (~$6/day)** |

Always run `./delete-all.sh` when not in use.
