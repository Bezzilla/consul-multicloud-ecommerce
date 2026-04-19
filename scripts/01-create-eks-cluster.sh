#!/bin/bash
# Script 1: Provision EKS cluster on AWS using Terraform
# Based on: https://gitlab.com/twn-youtube/consul-crash-course
# Prerequisites: AWS CLI, Terraform >= 1.0, kubectl

set -e

echo "=== Step 1: Create EKS Cluster on AWS ==="

cd "$(dirname "$0")/../terraform"

# Copy example vars file if terraform.tfvars doesn't exist
if [ ! -f terraform.tfvars ]; then
  cp terraform.tfvars.example terraform.tfvars
  echo "Created terraform.tfvars - please edit with your AWS credentials before continuing"
  exit 1
fi

echo "Initialising Terraform..."
terraform init

echo "Planning infrastructure..."
terraform plan -var-file terraform.tfvars

echo "Applying infrastructure (EKS cluster will take ~15 minutes)..."
terraform apply -var-file terraform.tfvars -auto-approve

echo "=== EKS Cluster Created ==="

echo "Configuring kubectl for EKS..."
AWS_REGION=$(terraform output -raw aws_region 2>/dev/null || echo "eu-central-1")
CLUSTER_NAME=$(terraform output -raw cluster_name 2>/dev/null || echo "myapp-eks-cluster")

aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"

echo "Verifying cluster access..."
kubectl get nodes

echo "=== EKS cluster ready. Context: $(kubectl config current-context) ==="
