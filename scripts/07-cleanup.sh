#!/bin/bash
# Script 7: Tear down all resources (run when done to avoid AWS billing)
# WARNING: This destroys the EKS cluster and all deployed resources

set -e

echo "=== Cleanup: Destroy all cloud resources ==="
echo ""
echo "WARNING: This will permanently destroy:"
echo "  - EKS cluster (AWS) and all workloads"
echo "  - VPC, subnets, NAT gateway (AWS)"
echo "  - All Consul configuration"
echo ""
read -rp "Type 'yes' to confirm destruction: " confirm
if [ "$confirm" != "yes" ]; then
  echo "Cancelled."
  exit 0
fi

echo ""
echo "Removing Kubernetes resources from EKS..."
kubectl delete -f "$(dirname "$0")/../kubernetes/config-consul.yaml" --ignore-not-found
kubectl delete -f "$(dirname "$0")/../kubernetes/service-resolver.yaml" --ignore-not-found

echo ""
echo "Uninstalling Consul from EKS..."
helm uninstall consul -n consul || true

echo ""
echo "Destroying EKS cluster via Terraform..."
cd "$(dirname "$0")/../terraform"
terraform destroy -var-file terraform.tfvars -auto-approve

echo ""
echo "=== All AWS resources destroyed ==="
echo "Remember to also delete your LKE cluster from the Linode Cloud Manager."
