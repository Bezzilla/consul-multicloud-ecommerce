#!/bin/bash
# Script 3: Install Consul on the LKE (Linode Kubernetes Engine) cluster via Helm
# Based on: https://gitlab.com/twn-youtube/consul-crash-course
# Prerequisites: helm, kubectl, linode-cli (for cluster setup)
#
# LKE cluster setup (run once):
#   linode-cli lke cluster-create \
#     --label myapp-lke-cluster \
#     --region eu-central \
#     --k8s_version 1.27 \
#     --node_pools.type g6-standard-2 \
#     --node_pools.count 3
#
# Get kubeconfig:
#   linode-cli lke kubeconfig-view <cluster-id> --text --no-headers > lke-kubeconfig.yaml
#   export KUBECONFIG=lke-kubeconfig.yaml

set -e

echo "=== Step 3: Install Consul on LKE ==="

echo "Current context: $(kubectl config current-context)"
read -rp "Is this your LKE context? (y/n): " confirm
if [ "$confirm" != "y" ]; then
  echo "Switch to LKE context first: kubectl config use-context <lke-context>"
  exit 1
fi

echo "Adding HashiCorp Helm repository..."
helm repo add hashicorp https://helm.releases.hashicorp.com
helm repo update

echo "Installing Consul on LKE (datacenter: dc2)..."
helm install consul hashicorp/consul \
  --values "$(dirname "$0")/../kubernetes/consul-values.yaml" \
  --namespace consul \
  --create-namespace \
  --version "1.0.0" \
  --set global.datacenter=dc2

echo "Waiting for Consul pods to be ready..."
kubectl wait --for=condition=ready pod \
  -l app=consul \
  -n consul \
  --timeout=300s

echo "=== Consul installed on LKE ==="
kubectl get pods -n consul

echo ""
echo "Applying Mesh Gateway config (enables peering through mesh gateways)..."
kubectl apply -f "$(dirname "$0")/../kubernetes/consul-mesh-gateway.yaml"

echo ""
echo "Deploying shippingservice on LKE (the service that will be exported to EKS)..."
kubectl apply -f "$(dirname "$0")/../kubernetes/config.yaml" \
  --selector="app=shippingservice"

echo ""
echo "Exporting shippingservice to EKS peer..."
kubectl apply -f "$(dirname "$0")/../kubernetes/exported-service.yaml"

echo ""
echo "Consul UI LoadBalancer IP (LKE):"
kubectl get svc consul-ui -n consul
