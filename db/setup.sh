#!/usr/bin/env bash
# setup.sh — Create the kind cluster, label nodes, and deploy all databases.
# Usage: chmod +x setup.sh && ./setup.sh
set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m' # No color

log()  { echo -e "${GREEN}[✓]${NC} $1"; }
info() { echo -e "${CYAN}[i]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
err()  { echo -e "${RED}[✗]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLUSTER_NAME="db-cluster"

# ─── Prerequisite Checks ──────────────────────────────────────────
info "Checking prerequisites..."
for cmd in docker kind kubectl; do
  if ! command -v "$cmd" &>/dev/null; then
    err "$cmd is not installed. Please install it first."
    exit 1
  fi
done
log "All prerequisites found."

# ─── Create Kind Cluster ──────────────────────────────────────────
if kind get clusters 2>/dev/null | grep -q "^${CLUSTER_NAME}$"; then
  warn "Cluster '${CLUSTER_NAME}' already exists. Skipping creation."
else
  info "Creating kind cluster '${CLUSTER_NAME}'..."
  kind create cluster --config "${SCRIPT_DIR}/kind-config.yaml"
  log "Cluster created."
fi

# ─── Wait for Nodes ──────────────────────────────────────────────
info "Waiting for all nodes to be Ready..."
kubectl wait --for=condition=Ready nodes --all --timeout=120s
log "All nodes are Ready."

# ─── Label Worker Nodes ──────────────────────────────────────────
# Get worker node names (exclude control-plane)
WORKERS=($(kubectl get nodes --no-headers -o custom-columns=':metadata.name' | grep -v control-plane))

if [ ${#WORKERS[@]} -lt 3 ]; then
  err "Expected 3 worker nodes, found ${#WORKERS[@]}."
  exit 1
fi

info "Labeling worker nodes..."
kubectl label node "${WORKERS[0]}" db-role=mongo   --overwrite
kubectl label node "${WORKERS[1]}" db-role=postgres --overwrite
kubectl label node "${WORKERS[2]}" db-role=redis    --overwrite
log "Node labels applied:"
echo "   ${WORKERS[0]} → db-role=mongo"
echo "   ${WORKERS[1]} → db-role=postgres"
echo "   ${WORKERS[2]} → db-role=redis"

# ─── Create Namespace & RBAC ─────────────────────────────────────
info "Creating namespace and RBAC..."
kubectl apply -f "${SCRIPT_DIR}/namespace/"
log "Namespace 'db-cluster' created."

# ─── Create Storage (PV/PVC) ─────────────────────────────────────
info "Creating PersistentVolumes and PersistentVolumeClaims..."
kubectl apply -f "${SCRIPT_DIR}/storage/"
log "Storage resources created."

# ─── Deploy MongoDB ──────────────────────────────────────────────
info "Deploying MongoDB..."
kubectl apply -f "${SCRIPT_DIR}/mongodb/"
log "MongoDB manifests applied."

# ─── Deploy PostgreSQL ───────────────────────────────────────────
info "Deploying PostgreSQL..."
kubectl apply -f "${SCRIPT_DIR}/postgresql/"
log "PostgreSQL manifests applied."

# ─── Deploy Redis ────────────────────────────────────────────────
info "Deploying Redis..."
kubectl apply -f "${SCRIPT_DIR}/redis/"
log "Redis manifests applied."

# ─── Wait for Pods ───────────────────────────────────────────────
info "Waiting for all database pods to be Ready (timeout: 180s)..."
kubectl wait --for=condition=Ready pod --all -n db-cluster --timeout=180s
log "All database pods are Running and Ready!"

# ─── Summary ─────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}    Database Cluster is Ready!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo ""
echo "Nodes:"
kubectl get nodes -o wide --no-headers | sed 's/^/  /'
echo ""
echo "Pods:"
kubectl get pods -n db-cluster -o wide --no-headers | sed 's/^/  /'
echo ""
echo "PVCs:"
kubectl get pvc -n db-cluster --no-headers | sed 's/^/  /'
echo ""
echo -e "${CYAN}Quick verification commands:${NC}"
echo '  # MongoDB'
echo '  kubectl exec -n db-cluster mongodb-0 -- mongosh -u admin -p admin123 --eval "db.runCommand({ping:1})"'
echo '  # PostgreSQL'
echo '  kubectl exec -n db-cluster postgresql-0 -- psql -U admin -d postgres -c "SELECT 1;"'
echo '  # Redis'
echo '  kubectl exec -n db-cluster redis-0 -- redis-cli -a admin123 ping'
