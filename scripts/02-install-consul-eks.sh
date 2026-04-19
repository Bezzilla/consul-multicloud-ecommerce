#!/bin/bash
# Script 2: Install Consul on the EKS cluster via Helm
# Based on: https://gitlab.com/twn-youtube/consul-crash-course
# Prerequisites: helm, kubectl pointed at EKS cluster

set -e

echo "=== Step 2: Install Consul on EKS ==="

# Ensure kubectl is pointing at EKS
echo "Current context: $(kubectl config current-context)"
read -rp "Is this your EKS context? (y/n): " confirm
if [ "$confirm" != "y" ]; then
  echo "Switch to EKS context first: kubectl config use-context <eks-context>"
  exit 1
fi

echo "Adding HashiCorp Helm repository..."
helm repo add hashicorp https://helm.releases.hashicorp.com
helm repo update

echo "Installing Consul on EKS (datacenter: dc1)..."
helm install consul hashicorp/consul \
  --values "$(dirname "$0")/../kubernetes/consul-values.yaml" \
  --namespace consul \
  --create-namespace \
  --version "1.0.0"

echo "Waiting for Consul pods to be ready..."
kubectl wait --for=condition=ready pod \
  -l app=consul \
  -n consul \
  --timeout=300s

echo "=== Consul installed on EKS ==="
kubectl get pods -n consul

echo ""
echo "Applying Mesh Gateway config (enables peering through mesh gateways)..."
kubectl apply -f "$(dirname "$0")/../kubernetes/consul-mesh-gateway.yaml"

echo ""
echo "Consul UI LoadBalancer IP:"
kubectl get svc consul-ui -n consul
