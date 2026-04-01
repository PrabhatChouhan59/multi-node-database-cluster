# 3-Node Database Cluster on Kind

A complete local Kubernetes setup running **MongoDB**, **PostgreSQL**, and **Redis** — each on a dedicated worker node using kind (Kubernetes IN Docker).

```
┌─────────────────────────────────────────────────────────────┐
│                    kind: db-cluster                          │
│                                                             │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   Worker 1    │  │   Worker 2    │  │   Worker 3    │      │
│  │  db-role:     │  │  db-role:     │  │  db-role:     │      │
│  │    mongo      │  │    postgres   │  │    redis      │      │
│  │              │  │              │  │              │      │
│  │  ┌────────┐  │  │  ┌────────┐  │  │  ┌────────┐  │      │
│  │  │MongoDB │  │  │  │Postgres│  │  │  │ Redis  │  │      │
│  │  │  :27017│  │  │  │  :5432 │  │  │  │  :6379 │  │      │
│  │  └────────┘  │  │  └────────┘  │  │  └────────┘  │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│                                                             │
│  ┌──────────────────────────────────────────────────────┐   │
│  │              Control Plane Node                       │   │
│  └──────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

> **Note**: This is for **local development/learning**, not production use.

---

## Prerequisites

### System Requirements

| Resource | Minimum | Recommended |
|----------|---------|-------------|
| RAM      | 4 GB free | 8 GB free |
| CPU      | 2 cores | 4 cores |
| Disk     | 10 GB free | 20 GB free |
| Docker   | Running with 4 GB+ memory allocated |

### Install Required Tools

```bash
# 1. Docker (if not already installed)
sudo apt-get update
sudo apt-get install -y docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
# ⚠ Log out and back in for group change to take effect

# 2. kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
chmod +x kubectl
sudo mv kubectl /usr/local/bin/

# 3. kind
curl -Lo kind https://kind.sigs.k8s.io/dl/v0.27.0/kind-linux-amd64
chmod +x kind
sudo mv kind /usr/local/bin/

# 4. Helm (optional, for future use)
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

Verify installations:

```bash
docker --version
kubectl version --client
kind version
```

---

## Quick Start (Automated)

```bash
# One-command setup
chmod +x setup.sh teardown.sh
./setup.sh

# When done, tear everything down
./teardown.sh
```

---

## Step-by-Step Manual Setup

### 1. Create the Kind Cluster

```bash
kind create cluster --config kind-config.yaml
```

This creates 1 control-plane + 3 worker nodes. Verify:

```bash
kubectl get nodes
# NAME                       STATUS   ROLES           AGE   VERSION
# db-cluster-control-plane   Ready    control-plane   1m    v1.x.x
# db-cluster-worker          Ready    <none>          1m    v1.x.x
# db-cluster-worker2         Ready    <none>          1m    v1.x.x
# db-cluster-worker3         Ready    <none>          1m    v1.x.x
```

### 2. Label Worker Nodes

Assign each worker a database role so pods get scheduled on the correct node:

```bash
# Get worker node names
WORKERS=($(kubectl get nodes --no-headers -o custom-columns=':metadata.name' | grep -v control-plane))

# Label them
kubectl label node "${WORKERS[0]}" db-role=mongo   --overwrite
kubectl label node "${WORKERS[1]}" db-role=postgres --overwrite
kubectl label node "${WORKERS[2]}" db-role=redis    --overwrite

# Verify labels
kubectl get nodes --show-labels | grep db-role
```

### 3. Create Namespace & RBAC

```bash
kubectl apply -f namespace/
# Creates: namespace/db-cluster, ServiceAccount, Role, RoleBinding
```

### 4. Create Storage (PV/PVC)

```bash
kubectl apply -f storage/
# Creates: 3 PersistentVolumes + 3 PersistentVolumeClaims

# Verify PVCs are Bound:
kubectl get pvc -n db-cluster
```

### 5. Deploy MongoDB

```bash
kubectl apply -f mongodb/
# Creates: Secret, ConfigMap, StatefulSet, Headless Service

kubectl get pods -n db-cluster -l app=mongodb -w
# Wait until STATUS = Running and READY = 1/1
```

### 6. Deploy PostgreSQL

```bash
kubectl apply -f postgresql/
# Creates: Secret, ConfigMap, StatefulSet, Headless Service

kubectl get pods -n db-cluster -l app=postgresql -w
# Wait until STATUS = Running and READY = 1/1
```

### 7. Deploy Redis

```bash
kubectl apply -f redis/
# Creates: Secret, ConfigMap, StatefulSet, Headless Service

kubectl get pods -n db-cluster -l app=redis -w
# Wait until STATUS = Running and READY = 1/1
```

---

## Verification

### Check All Resources

```bash
# All pods should be Running
kubectl get pods -n db-cluster -o wide

# All PVCs should be Bound
kubectl get pvc -n db-cluster

# All services
kubectl get svc -n db-cluster

# Nodes with labels
kubectl get nodes --show-labels | grep db-role
```

### Test Database Connections

```bash
# MongoDB — should return { ok: 1 }
kubectl exec -n db-cluster mongodb-0 -- \
  mongosh -u admin -p admin123 --eval "db.runCommand({ping:1})"

# PostgreSQL — should return 1
kubectl exec -n db-cluster postgresql-0 -- \
  psql -U admin -d postgres -c "SELECT 1;"

# Redis — should return PONG
kubectl exec -n db-cluster redis-0 -- \
  redis-cli -a admin123 ping
```

### Interactive Shell into Each Database

```bash
# MongoDB shell
kubectl exec -it -n db-cluster mongodb-0 -- mongosh -u admin -p admin123

# PostgreSQL shell
kubectl exec -it -n db-cluster postgresql-0 -- psql -U admin -d postgres

# Redis CLI
kubectl exec -it -n db-cluster redis-0 -- redis-cli -a admin123
```

---

## Project Structure

```
db/
├── kind-config.yaml          # Kind cluster: 1 control-plane + 3 workers
├── setup.sh                  # Automated setup script
├── teardown.sh               # Automated teardown script
├── README.md                 # This file
│
├── namespace/
│   └── namespace.yaml        # Namespace, ServiceAccount, Role, RoleBinding
│
├── storage/
│   ├── mongo-pv-pvc.yaml     # PV + PVC for MongoDB (2Gi)
│   ├── postgres-pv-pvc.yaml  # PV + PVC for PostgreSQL (2Gi)
│   └── redis-pv-pvc.yaml     # PV + PVC for Redis (1Gi)
│
├── mongodb/
│   ├── secret.yaml           # Credentials (admin/admin123)
│   ├── configmap.yaml        # mongod.conf
│   ├── statefulset.yaml      # StatefulSet with probes & node affinity
│   └── service.yaml          # Headless ClusterIP service
│
├── postgresql/
│   ├── secret.yaml           # Credentials (admin/admin123)
│   ├── configmap.yaml        # postgresql.conf + pg_hba.conf
│   ├── statefulset.yaml      # StatefulSet with probes & node affinity
│   └── service.yaml          # Headless ClusterIP service
│
└── redis/
    ├── secret.yaml           # Password (admin123)
    ├── configmap.yaml        # redis.conf
    ├── statefulset.yaml      # StatefulSet with probes & node affinity
    └── service.yaml          # Headless ClusterIP service
```

---

## Credentials

| Database   | Username | Password  | Port  |
|------------|----------|-----------|-------|
| MongoDB    | admin    | admin123  | 27017 |
| PostgreSQL | admin    | admin123  | 5432  |
| Redis      | —        | admin123  | 6379  |

---

## Teardown

```bash
# Automated
./teardown.sh

# Or manually:
kubectl delete namespace db-cluster
kubectl delete pv mongo-pv postgres-pv redis-pv
kind delete cluster --name db-cluster
```

---

## Optional Enhancements

These are **not implemented** but can be added on request:

### Helm Chart Alternatives
- **MongoDB**: `helm install mongodb bitnami/mongodb -n db-cluster`
- **PostgreSQL**: `helm install postgresql bitnami/postgresql -n db-cluster`
- **Redis**: `helm install redis bitnami/redis -n db-cluster`

### Expose Databases Outside the Cluster

```bash
# Port-forward (simplest)
kubectl port-forward -n db-cluster svc/mongodb-svc 27017:27017 &
kubectl port-forward -n db-cluster svc/postgresql-svc 5432:5432 &
kubectl port-forward -n db-cluster svc/redis-svc 6379:6379 &
```

Or change service type to `NodePort` in the service YAMLs.

### Prometheus Monitoring
- MongoDB exporter: `percona/mongodb_exporter`
- PostgreSQL exporter: `prometheuscommunity/postgres-exporter`
- Redis exporter: `oliver006/redis_exporter`

---

## Troubleshooting

```bash
# Pod not starting? Check events:
kubectl describe pod <pod-name> -n db-cluster

# View container logs:
kubectl logs <pod-name> -n db-cluster

# PVC stuck in Pending? Check PV:
kubectl get pv
kubectl describe pvc <pvc-name> -n db-cluster

# Node not Ready? Check kind:
docker ps  # ensure kind containers are running
kind get clusters
```
