#!/bin/bash
# Script 5: Deploy Online Boutique microservices on EKS with Consul service mesh
# Based on: https://gitlab.com/twn-youtube/consul-crash-course
# Prerequisites: kubectl pointed at EKS, Consul installed and peering configured

set -e

echo "=== Step 5: Deploy Online Boutique on EKS with Consul ==="

echo "Current context: $(kubectl config current-context)"
read -rp "Is this your EKS context? (y/n): " confirm
if [ "$confirm" != "y" ]; then
  echo "Switch to EKS context first."
  exit 1
fi

MANIFEST="$(dirname "$0")/../kubernetes/config-consul.yaml"

echo "Deploying all Online Boutique microservices (with Consul sidecar injection)..."
kubectl apply -f "$MANIFEST"

echo ""
echo "Waiting for all deployments to be ready (this may take a few minutes)..."
kubectl wait deployment \
  emailservice recommendationservice productcatalogservice \
  paymentservice currencyservice shippingservice adservice \
  cartservice checkoutservice frontend redis-cart \
  --for=condition=available \
  --timeout=300s

echo ""
echo "=== All services deployed ==="
kubectl get pods
echo ""
kubectl get svc

echo ""
echo "Frontend external URL:"
kubectl get svc frontend-external -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
echo ""
echo "(If hostname is empty, try IP: kubectl get svc frontend-external -o jsonpath='{.status.loadBalancer.ingress[0].ip}')"
