#!/bin/bash
set -e

echo ">>> Starting RDS..."
aws rds start-db-instance \
  --db-instance-identifier pt43-mysql \
  --region ca-central-1 \
  --output text --query 'DBInstance.DBInstanceStatus'

echo ">>> Waiting for RDS to be available (~3-5 min)..."
aws rds wait db-instance-available \
  --db-instance-identifier pt43-mysql \
  --region ca-central-1
echo "RDS ready."

echo ">>> Scaling EKS nodes to 2..."
eksctl scale nodegroup \
  --cluster pt43-eks \
  --name pt43-nodes \
  --nodes 2 \
  --nodes-min 1 \
  --region ca-central-1

echo ">>> Waiting for nodes to be Ready (~2-3 min)..."
kubectl wait --for=condition=Ready nodes --all --timeout=300s

echo ">>> Restarting app pods..."
kubectl rollout restart deployment/backend deployment/frontend
kubectl rollout status deployment/backend
kubectl rollout status deployment/frontend

echo ""
echo "Done. App is live at:"
echo "http://$(kubectl get ingress app-ingress -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')/"
