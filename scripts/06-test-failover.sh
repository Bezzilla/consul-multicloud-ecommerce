#!/bin/bash
# Script 6: Test Consul failover - simulate shippingservice outage on EKS
# Based on: https://gitlab.com/twn-youtube/consul-crash-course
#
# Expected behaviour:
#   1. shippingservice on EKS is scaled to 0 (simulates outage)
#   2. Consul ServiceResolver detects the failure
#   3. Traffic automatically fails over to shippingservice on the LKE peer
#   4. Frontend continues working (checkout still works)
#   5. Restore shippingservice on EKS — traffic returns to local instance

set -e

EKS_CONTEXT="${EKS_CONTEXT:-$(kubectl config current-context)}"

echo "=== Step 6: Test Cross-Cluster Failover ==="
echo "EKS context: $EKS_CONTEXT"

echo ""
echo "--- Current shippingservice status on EKS ---"
kubectl --context="$EKS_CONTEXT" get deployment shippingservice

FRONTEND_URL=$(kubectl --context="$EKS_CONTEXT" get svc frontend-external \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || \
  kubectl --context="$EKS_CONTEXT" get svc frontend-external \
  -o jsonpath='{.status.loadBalancer.ingress[0].ip}')

echo ""
echo "Frontend URL: http://$FRONTEND_URL"
echo "Open the URL in your browser now to confirm the shop is working."
echo ""
read -rp "Press ENTER to simulate shippingservice outage on EKS..."

echo ""
echo "--- Scaling shippingservice to 0 on EKS (simulating outage) ---"
kubectl --context="$EKS_CONTEXT" scale deployment shippingservice --replicas=0

echo "Waiting 15s for Consul to detect the failure and activate failover..."
sleep 15

echo ""
echo "shippingservice pods on EKS:"
kubectl --context="$EKS_CONTEXT" get pods -l app=shippingservice

echo ""
echo "Consul is now routing shippingservice traffic to the LKE peer cluster."
echo "Refresh the frontend in your browser and test the checkout flow."
echo "(The shop should still work — shipping is served from LKE via mesh gateway)"
echo ""
read -rp "Press ENTER to restore shippingservice on EKS..."

echo ""
echo "--- Restoring shippingservice on EKS ---"
kubectl --context="$EKS_CONTEXT" scale deployment shippingservice --replicas=1

kubectl --context="$EKS_CONTEXT" wait deployment shippingservice \
  --for=condition=available --timeout=120s

echo ""
echo "=== Failover test complete ==="
echo "shippingservice is restored on EKS. Traffic returns to local instance automatically."
kubectl --context="$EKS_CONTEXT" get pods -l app=shippingservice
