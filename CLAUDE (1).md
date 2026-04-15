# 05-K8S-FullStack

## Project Overview
Full-stack application deployed on Kubernetes (AWS EKS). The goal is to learn Docker, ECR, VPC, EKS, and K8s deployments end-to-end. The app itself is intentionally simple — infra is the main focus.

## Tech Stack

| Layer        | Tech                        |
|--------------|-----------------------------|
| Backend      | Go + Gin                    |
| Frontend     | React + Vite                |
| Database     | MySQL (local) → RDS (AWS)   |
| Containers   | Docker + AWS ECR            |
| Orchestration| Kubernetes on AWS EKS       |
| Networking   | AWS VPC (10.0.0.0/28) + ALB |

## Project Structure

```
05-K8S-FullStack/
├── CLAUDE.md
├── docker-compose.yml          # Local dev wiring
├── backend/
│   ├── main.go
│   ├── go.mod
│   ├── go.sum
│   ├── handlers/               # Gin route handlers
│   ├── models/                 # DB structs (GORM)
│   ├── db/                     # DB connection setup
│   └── Dockerfile
├── frontend/
│   ├── src/
│   │   ├── components/
│   │   ├── pages/
│   │   ├── api/                # Axios API calls
│   │   └── main.jsx
│   ├── package.json
│   ├── vite.config.js
│   └── Dockerfile
└── k8s/
    ├── backend-deployment.yaml
    ├── backend-service.yaml
    ├── frontend-deployment.yaml
    ├── frontend-service.yaml
    ├── mysql-deployment.yaml
    ├── mysql-service.yaml
    ├── configmap.yaml
    ├── secret.yaml
    └── ingress.yaml
```

## Common Commands

### Backend (Go + Gin)
```bash
cd backend
go mod tidy                  # Install dependencies
go run main.go               # Run locally (port 8080)
go build -o app .            # Build binary
```

### Frontend (React + Vite)
```bash
cd frontend
npm install                  # Install dependencies
npm run dev                  # Dev server (port 5173)
npm run build                # Production build
```

### Docker Compose (local full stack)
```bash
docker-compose up --build    # Start all 3 services
docker-compose down          # Stop all
docker-compose down -v       # Stop and remove volumes
```

### Docker (individual)
```bash
docker build -t backend ./backend
docker build -t frontend ./frontend
docker run -p 8080:8080 backend
```

### AWS ECR
```bash
aws ecr get-login-password --region ca-central-1 | docker login --username AWS --password-stdin <account_id>.dkr.ecr.ca-central-1.amazonaws.com
docker tag backend:latest <ecr_url>/backend:latest
docker push <ecr_url>/backend:latest
```

### Kubernetes
```bash
kubectl apply -f k8s/               # Apply all manifests
kubectl get pods                     # List pods
kubectl get services                 # List services
kubectl logs <pod-name>              # View logs
kubectl describe pod <pod-name>      # Debug pod
kubectl rollout restart deployment/backend
```

## Backend Conventions (Go + Gin)

- Entry point: `main.go` — sets up router, DB, and starts server on `:8080`
- Route handlers go in `handlers/` — one file per resource (e.g., `product_handler.go`)
- DB models go in `models/` — use GORM struct tags
- DB connection logic in `db/db.go`
- Use `godotenv` to load `.env` for local config
- Return JSON responses always — `c.JSON(statusCode, gin.H{...})`
- Error responses format: `{ "error": "message" }`
- Success responses format: `{ "data": ... }` or `{ "message": "...", "data": ... }`

### Environment Variables (Backend)
```
DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=password
DB_NAME=appdb
PORT=8080
```

## Frontend Conventions (React + Vite)

- All API calls go through `src/api/` — never call fetch/axios directly in components
- Use functional components only — no class components
- Pages go in `src/pages/`, reusable UI in `src/components/`
- Backend API base URL comes from `VITE_API_URL` env variable
- Use `.env` file locally: `VITE_API_URL=http://localhost:8080`

## Database

- ORM: GORM (Go)
- Local: MySQL running in Docker via `docker-compose.yml`
- AWS: RDS MySQL (same schema, different connection string)
- Auto-migrate on startup using `db.AutoMigrate(&Model{})`

## Docker Guidelines

- Backend Dockerfile: multi-stage build (builder → minimal final image)
- Frontend Dockerfile: build with Node, serve with Nginx
- Always use `.dockerignore` to exclude `node_modules`, `.env`, `*.log`
- Backend image target size: ~15-25MB (Go binary)
- Frontend image target size: ~30-50MB (Nginx + static)

## Kubernetes Guidelines

- Namespace: `default` (for now)
- All secrets (DB password, etc.) go in `k8s/secret.yaml` — base64 encoded
- Non-sensitive config goes in `k8s/configmap.yaml`
- Backend and frontend each get a `Deployment` + `Service`
- Expose frontend via `ingress.yaml` using AWS ALB Ingress Controller
- Backend service type: `ClusterIP` (internal only)
- Frontend service type: `ClusterIP` (exposed via Ingress)

## AWS Infrastructure

- Region: `ca-central-1` (Canada Central)
- VPC CIDR: `10.0.0.0/16`
- Subnet: `10.0.0.0/28` (private subnet for K8s nodes)
- ECR: private registry for Docker images
- EKS: managed Kubernetes cluster (see `eksctl-config.yaml`)
- RDS: MySQL, private subnet, accessed only from EKS pods

## EKS Cluster (`eksctl-config.yaml`)

Cluster is defined using `eksctl` with the following configuration:

| Field              | Value           |
|--------------------|-----------------|
| Cluster name       | `pt43-eks`      |
| Region             | `ca-central-1`  |
| Node group name    | `pt43-nodes`    |
| Instance type      | `t3.medium`     |
| Desired capacity   | 2 nodes         |
| Min size           | 1 node          |
| Max size           | 3 nodes         |
| SSH access         | Disabled        |
| Node label         | `env=learning`  |
| Tags               | `Environment=learning`, `Project=pt43` |

### Create / Delete the cluster
```bash
# Create
eksctl create cluster -f eksctl-config.yaml

# Delete
eksctl delete cluster -f eksctl-config.yaml
```

### Verify after creation
```bash
eksctl get cluster --region ca-central-1
kubectl get nodes
```

## Build Phases

| Phase | Task                                      | Status |
|-------|-------------------------------------------|--------|
| 1     | Go + Gin CRUD REST API                    | [x]    |
| 2     | React + Vite frontend                     | [x]    |
| 3     | Docker Compose local wiring               | [x]    |
| 4     | Dockerfiles (backend + frontend)          | [x]    |
| 5     | Push images to AWS ECR                    | [x]    |
| 6     | AWS VPC + EKS cluster setup               | [x]    |
| 7     | K8s manifests (deployments, services)     | [x]    |
| 8     | Ingress + AWS Load Balancer               | [x]    |
| 9     | MySQL pod → AWS RDS migration             | [x]    |

## Do's and Don'ts

**DO:**
- Keep the app logic simple — CRUD only, no complex business logic
- Focus energy on infra (Docker, K8s, AWS)
- Test locally with Docker Compose before pushing to EKS
- Use environment variables for all config — never hardcode
- Use multi-stage Dockerfiles to keep images small

**DON'T:**
- Don't put secrets in code or Dockerfiles
- Don't use `latest` tag in K8s manifests — use versioned tags
- Don't expose backend directly to the internet — route through frontend/ingress
- Don't skip `.dockerignore` — it bloats images

## Key Learning Goals

1. Containerize a multi-service app with Docker
2. Push and manage images in AWS ECR
3. Set up VPC, subnets, and security groups on AWS
4. Deploy and manage workloads on Kubernetes (EKS)
5. Expose services using AWS Load Balancer + Ingress
6. Manage K8s config with ConfigMaps and Secrets
