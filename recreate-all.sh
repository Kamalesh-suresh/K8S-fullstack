#!/bin/bash
set -e

echo "========================================"
echo " RECREATING ALL RESOURCES"
echo "========================================"

# Step 1: Create EKS cluster
echo ""
echo "[1/7] Creating EKS cluster (~13-15 min)..."
eksctl create cluster -f eksctl-config.yaml

echo "Nodes ready:"
kubectl get nodes

# Step 2: Install AWS Load Balancer Controller
echo ""
echo "[2/7] Setting up AWS Load Balancer Controller..."

eksctl utils associate-iam-oidc-provider \
  --region ca-central-1 --cluster pt43-eks --approve

# Re-create IAM policy (ignore error if it already exists)
aws iam create-policy \
  --policy-name AWSLoadBalancerControllerIAMPolicy \
  --policy-document file:///tmp/lbc-iam-policy.json \
  --region ca-central-1 2>/dev/null || echo "IAM policy already exists, skipping."

# Download policy if not already present
if [ ! -f /tmp/lbc-iam-policy.json ]; then
  curl -fsSo /tmp/lbc-iam-policy.json \
    https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v2.11.0/docs/install/iam_policy.json
fi

aws iam create-policy \
  --policy-name AWSLoadBalancerControllerIAMPolicy \
  --policy-document file:///tmp/lbc-iam-policy.json 2>/dev/null \
  || echo "IAM policy already exists, continuing."

eksctl create iamserviceaccount \
  --cluster pt43-eks \
  --namespace kube-system \
  --name aws-load-balancer-controller \
  --attach-policy-arn arn:aws:iam::992382809089:policy/AWSLoadBalancerControllerIAMPolicy \
  --override-existing-serviceaccounts \
  --region ca-central-1 \
  --approve

VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
  --query 'Vpcs[0].VpcId' --output text --region ca-central-1)
echo "VPC: $VPC_ID"

export PATH=$HOME/.local/bin:$PATH
helm repo add eks https://aws.github.io/eks-charts 2>/dev/null || true
helm repo update

helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=pt43-eks \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set region=ca-central-1 \
  --set vpcId=$VPC_ID

echo "Load Balancer Controller installed."

# Step 3: Create RDS security group in the new VPC
echo ""
echo "[3/7] Creating RDS security group..."

NODE_SG=$(aws ec2 describe-security-groups \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
            "Name=group-name,Values=*ClusterSharedNodeSecurityGroup*" \
  --query 'SecurityGroups[0].GroupId' --output text --region ca-central-1)
echo "EKS node SG: $NODE_SG"

RDS_SG=$(aws ec2 create-security-group \
  --group-name pt43-rds-sg \
  --description "RDS MySQL access from EKS nodes" \
  --vpc-id $VPC_ID \
  --region ca-central-1 \
  --query 'GroupId' --output text)
echo "RDS SG: $RDS_SG"

aws ec2 authorize-security-group-ingress \
  --group-id $RDS_SG \
  --protocol tcp --port 3306 \
  --source-group $NODE_SG \
  --region ca-central-1

# Step 4: Create RDS subnet group with new private subnets
echo ""
echo "[4/7] Creating RDS subnet group..."

PRIVATE_SUBNETS=$(aws ec2 describe-subnets \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=pt43-eks" \
            "Name=mapPublicIpOnLaunch,Values=false" \
  --query 'Subnets[*].SubnetId' --output text --region ca-central-1)
echo "Private subnets: $PRIVATE_SUBNETS"

aws rds create-db-subnet-group \
  --db-subnet-group-name pt43-rds-subnet-group \
  --db-subnet-group-description "Private subnets for pt43 RDS" \
  --subnet-ids $PRIVATE_SUBNETS \
  --region ca-central-1

# Step 5: Create RDS instance
echo ""
echo "[5/7] Creating RDS instance (~5-10 min)..."

aws rds create-db-instance \
  --db-instance-identifier pt43-mysql \
  --db-instance-class db.t3.micro \
  --engine mysql \
  --engine-version 8.0 \
  --master-username root \
  --master-user-password password \
  --db-name appdb \
  --db-subnet-group-name pt43-rds-subnet-group \
  --vpc-security-group-ids $RDS_SG \
  --no-publicly-accessible \
  --allocated-storage 20 \
  --storage-type gp2 \
  --no-multi-az \
  --backup-retention-period 0 \
  --region ca-central-1 \
  --output text --query 'DBInstance.DBInstanceStatus'

echo "Waiting for RDS to be available..."
aws rds wait db-instance-available \
  --db-instance-identifier pt43-mysql \
  --region ca-central-1

RDS_ENDPOINT=$(aws rds describe-db-instances \
  --db-instance-identifier pt43-mysql \
  --region ca-central-1 \
  --query 'DBInstances[0].Endpoint.Address' --output text)
echo "RDS endpoint: $RDS_ENDPOINT"

# Step 6: Update configmap with new RDS endpoint and apply all manifests
echo ""
echo "[6/7] Deploying Kubernetes manifests..."

sed -i "s|DB_HOST:.*|DB_HOST: $RDS_ENDPOINT|" k8s/configmap.yaml

kubectl apply -f k8s/

# Step 7: Wait for everything and print the URL
echo ""
echo "[7/7] Waiting for pods and ALB (~3-5 min)..."

kubectl rollout status deployment/backend
kubectl rollout status deployment/frontend

echo "Waiting for ALB address..."
for i in $(seq 1 24); do
  ADDRESS=$(kubectl get ingress app-ingress \
    -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null)
  if [ -n "$ADDRESS" ]; then
    break
  fi
  echo "  Still waiting... ($((i * 15))s)"
  sleep 15
done

echo ""
echo "========================================"
echo " EVERYTHING IS LIVE"
echo ""
echo " Frontend : http://$ADDRESS/"
echo " API      : http://$ADDRESS/api/products"
echo "========================================"
