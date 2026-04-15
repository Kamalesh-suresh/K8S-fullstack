#!/bin/bash
set -e

echo "========================================"
echo " DELETING ALL RESOURCES (zero cost)"
echo "========================================"

# Step 1: Remove K8s resources so ALB gets cleaned up properly
echo ""
echo "[1/5] Removing Kubernetes resources (ALB will be deleted)..."
kubectl delete -f k8s/ --ignore-not-found
echo "Waiting 30s for ALB to be fully removed..."
sleep 30

# Step 2: Delete EKS cluster (deletes VPC, subnets, NAT gateway, nodes, IAM roles)
echo ""
echo "[2/5] Deleting EKS cluster (~10-15 min)..."
eksctl delete cluster --name pt43-eks --region ca-central-1 --disable-eviction

# Step 3: Delete RDS instance
echo ""
echo "[3/5] Deleting RDS instance..."
aws rds delete-db-instance \
  --db-instance-identifier pt43-mysql \
  --skip-final-snapshot \
  --region ca-central-1 \
  --output text --query 'DBInstance.DBInstanceStatus' 2>/dev/null \
  || echo "RDS already deleted, skipping."

echo "Waiting for RDS to finish deleting..."
aws rds wait db-instance-deleted \
  --db-instance-identifier pt43-mysql \
  --region ca-central-1 2>/dev/null || true
echo "RDS done."

# Step 4: Delete RDS subnet group
echo ""
echo "[4/5] Deleting RDS subnet group..."
aws rds delete-db-subnet-group \
  --db-subnet-group-name pt43-rds-subnet-group \
  --region ca-central-1

# Step 5: Delete RDS security group
echo ""
echo "[5/5] Deleting RDS security group..."
SG_ID=$(aws ec2 describe-security-groups \
  --filters "Name=group-name,Values=pt43-rds-sg" \
  --query 'SecurityGroups[0].GroupId' \
  --output text --region ca-central-1)
if [ "$SG_ID" != "None" ] && [ -n "$SG_ID" ]; then
  aws ec2 delete-security-group --group-id $SG_ID --region ca-central-1
  echo "Security group $SG_ID deleted."
else
  echo "Security group not found, skipping."
fi

echo ""
echo "========================================"
echo " ALL DONE. Cost = \$0."
echo " ECR images are kept (no cost while unused)."
echo " Run ./recreate-all.sh when ready to demo."
echo "========================================"
