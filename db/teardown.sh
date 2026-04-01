#!/usr/bin/env bash
# teardown.sh — Delete the db-cluster namespace and the kind cluster.
# Usage: chmod +x teardown.sh && ./teardown.sh
set -euo pipefail

GREEN='\033[0;32m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

log()  { echo -e "${GREEN}[✓]${NC} $1"; }
info() { echo -e "${CYAN}[i]${NC} $1"; }
err()  { echo -e "${RED}[✗]${NC} $1"; }

CLUSTER_NAME="db-cluster"

# ─── Delete Namespace ────────────────────────────────────────────
if kubectl get namespace db-cluster &>/dev/null 2>&1; then
  info "Deleting namespace 'db-cluster'..."
  kubectl delete namespace db-cluster --timeout=60s
  log "Namespace deleted."
else
  info "Namespace 'db-cluster' does not exist. Skipping."
fi

# ─── Delete PVs (cluster-scoped) ────────────────────────────────
info "Cleaning up PersistentVolumes..."
kubectl delete pv mongo-pv postgres-pv redis-pv --ignore-not-found
log "PersistentVolumes cleaned up."

# ─── Delete Kind Cluster ────────────────────────────────────────
if kind get clusters 2>/dev/null | grep -q "^${CLUSTER_NAME}$"; then
  info "Deleting kind cluster '${CLUSTER_NAME}'..."
  kind delete cluster --name "${CLUSTER_NAME}"
  log "Cluster deleted."
else
  info "Kind cluster '${CLUSTER_NAME}' does not exist. Skipping."
fi

echo ""
log "Teardown complete. All resources have been cleaned up."
