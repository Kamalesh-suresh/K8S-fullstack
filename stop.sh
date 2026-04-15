#!/bin/bash
set -e

echo ">>> Stopping RDS..."
aws rds stop-db-instance \
  --db-instance-identifier pt43-mysql \
  --region ca-central-1 \
  --output text --query 'DBInstance.DBInstanceStatus'

echo ">>> Scaling EKS nodes to 0..."
eksctl scale nodegroup \
  --cluster pt43-eks \
  --name pt43-nodes \
  --nodes 0 \
  --nodes-min 0 \
  --region ca-central-1

echo ""
echo "Done. Cluster is idle. Saving ~$0.20/hr (nodes + RDS)."
echo "EKS control plane still runs at $0.10/hr."
echo "Run ./start.sh when ready to demo."
