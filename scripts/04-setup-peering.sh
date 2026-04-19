#!/bin/bash
# Script 4: Establish Consul Cluster Peering between EKS (dc1) and LKE (dc2)
# Based on: https://gitlab.com/twn-youtube/consul-crash-course
#
# This creates a bi-directional peering connection so services in each cluster
# can reach services in the other cluster through the Consul mesh gateway.
#
# Naming convention used in this demo:
#   - EKS cluster is the "acceptor" (named "eks" on the LKE side)
#   - LKE cluster is the "dialer"  (named "lke" on the EKS side)

set -e

EKS_CONTEXT="${EKS_CONTEXT:-}"
LKE_CONTEXT="${LKE_CONTEXT:-}"

if [ -z "$EKS_CONTEXT" ] || [ -z "$LKE_CONTEXT" ]; then
  echo "Usage: EKS_CONTEXT=<eks-ctx> LKE_CONTEXT=<lke-ctx> $0"
  echo ""
  echo "Available contexts:"
  kubectl config get-contexts
  exit 1
fi

echo "=== Step 4: Set Up Consul Cluster Peering ==="
echo "EKS context: $EKS_CONTEXT"
echo "LKE context: $LKE_CONTEXT"

echo ""
echo "--- 4a: Generate peering token on EKS (acceptor) ---"
kubectl --context="$EKS_CONTEXT" apply -f - <<EOF
apiVersion: consul.hashicorp.com/v1alpha1
kind: PeeringAcceptor
metadata:
  name: lke
  namespace: default
spec:
  peer:
    secret:
      name: "peering-token-lke"
      key: "data"
      backend: kubernetes
EOF

echo "Waiting for peering token to be generated..."
sleep 10
kubectl --context="$EKS_CONTEXT" get secret peering-token-lke -n default

echo ""
echo "--- 4b: Export peering token from EKS ---"
PEERING_TOKEN=$(kubectl --context="$EKS_CONTEXT" get secret peering-token-lke \
  -n default -o jsonpath='{.data.data}')

echo "Peering token extracted (base64-encoded)."

echo ""
echo "--- 4c: Create peering token secret on LKE ---"
kubectl --context="$LKE_CONTEXT" create secret generic peering-token-eks \
  --from-literal=data="$PEERING_TOKEN" \
  --namespace=default \
  --dry-run=client -o yaml | kubectl --context="$LKE_CONTEXT" apply -f -

echo ""
echo "--- 4d: Initiate peering from LKE (dialer) to EKS ---"
kubectl --context="$LKE_CONTEXT" apply -f - <<EOF
apiVersion: consul.hashicorp.com/v1alpha1
kind: PeeringDialer
metadata:
  name: eks
  namespace: default
spec:
  peer:
    secret:
      name: "peering-token-eks"
      key: "data"
      backend: kubernetes
EOF

echo ""
echo "Waiting for peering to establish..."
sleep 15

echo ""
echo "--- Peering Status (EKS side) ---"
kubectl --context="$EKS_CONTEXT" get peeringacceptor lke -n default

echo ""
echo "--- Applying service intentions on LKE (allow EKS frontend -> shippingservice) ---"
kubectl --context="$LKE_CONTEXT" apply -f "$(dirname "$0")/../kubernetes/intentions.yaml"

echo ""
echo "--- Applying service resolver on EKS (failover shippingservice -> LKE peer) ---"
kubectl --context="$EKS_CONTEXT" apply -f "$(dirname "$0")/../kubernetes/service-resolver.yaml"

echo ""
echo "=== Consul Peering established between EKS and LKE ==="
echo "Services exported from LKE to EKS are now accessible via Consul mesh."
