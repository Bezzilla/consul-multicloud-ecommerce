# Consul Service Mesh — Multi-Cloud E-Commerce Platform

A multi-cloud, multi-cluster Kubernetes deployment of the **Online Boutique** e-commerce application using **HashiCorp Consul** as a service mesh platform, with automatic cross-cluster failover.

> **Original Authors**
> - E-commerce application: [Google Cloud Platform](https://github.com/GoogleCloudPlatform/microservices-demo) (Apache 2.0)
> - Consul configuration & tutorial: [TechWorld with Nana](https://gitlab.com/twn-youtube/consul-crash-course) — [YouTube crash course](https://www.youtube.com/watch?v=s3I1kKKfjtQ)

---

## Architecture Overview

```
┌──────────────────────────────────────────────────────────────────┐
│                     Multi-Cloud Setup                            │
│                                                                  │
│  ┌────────────────────────┐    ┌──────────────────────────────┐  │
│  │   AWS EKS (dc1)        │    │   Linode LKE (dc2)           │  │
│  │                        │    │                              │  │
│  │  ┌──────────────────┐  │    │  ┌──────────────────────┐   │  │
│  │  │  Online Boutique  │  │    │  │  shippingservice      │   │  │
│  │  │  (10 services)   │  │    │  │  (failover target)   │   │  │
│  │  └──────────────────┘  │    │  └──────────────────────┘   │  │
│  │                        │    │                              │  │
│  │  ┌──────────────────┐  │    │  ┌──────────────────────┐   │  │
│  │  │  Consul Server   │◄─┼────┼─►│  Consul Server       │   │  │
│  │  │  + Mesh Gateway  │  │    │  │  + Mesh Gateway      │   │  │
│  │  └──────────────────┘  │    │  └──────────────────────┘   │  │
│  └────────────────────────┘    └──────────────────────────────┘  │
│            │                              │                       │
│            └──── Consul Cluster Peering ──┘                       │
└──────────────────────────────────────────────────────────────────┘
```

### Failover Flow

When `shippingservice` on EKS becomes unavailable:

1. Consul detects the health-check failure (within ~15 seconds)
2. `ServiceResolver` redirects traffic through the **Mesh Gateway**
3. Traffic flows to `shippingservice` on the **LKE peer cluster**
4. Frontend and checkout continue working with zero manual intervention
5. When EKS shippingservice recovers, traffic automatically returns

---

## Repository Structure

```
consul-multicloud-ecommerce/
├── README.md
├── .gitignore
│
├── kubernetes/                          # Kubernetes & Consul manifests
│   ├── consul-values.yaml               # Consul Helm chart values (both clusters)
│   ├── values-examples-with-explanations.yaml  # Reference values with comments
│   ├── config.yaml                      # Online Boutique (standard, no mesh)
│   ├── config-consul.yaml               # Online Boutique (Consul sidecar injection)
│   ├── consul-mesh-gateway.yaml         # Enables peering through mesh gateways
│   ├── exported-service.yaml            # Exports shippingservice from LKE to EKS
│   ├── intentions.yaml                  # Allows EKS frontend → LKE shippingservice
│   ├── service-resolver.yaml            # Failover: shippingservice → LKE peer
│   └── debug-pod.yaml                   # curl debug pod for network troubleshooting
│
├── terraform/                           # AWS EKS cluster provisioning
│   ├── main.tf                          # VPC + EKS cluster + EBS CSI
│   ├── providers.tf                     # AWS provider config
│   ├── variables.tf                     # Input variable declarations
│   ├── data.tf                          # AWS availability zones data source
│   └── terraform.tfvars.example         # Example credentials file (copy & fill in)
│
├── release/                             # GCP upstream manifests
│   └── kubernetes-manifests.yaml        # Unmodified GCP Online Boutique manifests
│
└── scripts/                             # Step-by-step setup scripts
    ├── 01-create-eks-cluster.sh         # Provision EKS with Terraform
    ├── 02-install-consul-eks.sh         # Install Consul on EKS via Helm
    ├── 03-install-consul-lke.sh         # Install Consul on LKE via Helm
    ├── 04-setup-peering.sh              # Establish Consul cluster peering
    ├── 05-deploy-microservices.sh       # Deploy Online Boutique on EKS
    ├── 06-test-failover.sh              # Simulate & verify failover
    └── 07-cleanup.sh                    # Destroy all cloud resources
```

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| `terraform` | >= 1.0 | Provision EKS cluster on AWS |
| `aws cli` | >= 2.x | AWS authentication & kubeconfig |
| `kubectl` | >= 1.27 | Kubernetes cluster management |
| `helm` | >= 3.x | Install Consul via Helm chart |
| `linode-cli` | any | Create LKE cluster (or use Linode Cloud Manager) |

---

## Step-by-Step Setup

### Step 1 — Create EKS Cluster (AWS)

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your AWS credentials

terraform init
terraform apply -var-file terraform.tfvars -auto-approve

# Configure kubectl
aws eks update-kubeconfig --region eu-central-1 --name myapp-eks-cluster
kubectl get nodes
```

Or use the script:
```bash
bash scripts/01-create-eks-cluster.sh
```

---

### Step 2 — Create LKE Cluster (Linode)

Via Linode Cloud Manager UI, or using the Linode CLI:

```bash
linode-cli lke cluster-create \
  --label myapp-lke-cluster \
  --region eu-central \
  --k8s_version 1.27 \
  --node_pools.type g6-standard-2 \
  --node_pools.count 3

# Download kubeconfig
linode-cli lke kubeconfig-view <CLUSTER_ID> --text --no-headers > lke-kubeconfig.yaml
export KUBECONFIG=lke-kubeconfig.yaml
kubectl get nodes
```

---

### Step 3 — Install Consul on Both Clusters

Add the HashiCorp Helm repository:

```bash
helm repo add hashicorp https://helm.releases.hashicorp.com
helm repo update
```

**Install on EKS (datacenter: dc1):**
```bash
kubectl config use-context <eks-context>

helm install consul hashicorp/consul \
  --values kubernetes/consul-values.yaml \
  --namespace consul \
  --create-namespace

kubectl get pods -n consul
```

**Install on LKE (datacenter: dc2):**
```bash
kubectl config use-context <lke-context>

helm install consul hashicorp/consul \
  --values kubernetes/consul-values.yaml \
  --namespace consul \
  --create-namespace \
  --set global.datacenter=dc2

kubectl get pods -n consul
```

**Apply Mesh Gateway config on BOTH clusters:**
```bash
kubectl apply -f kubernetes/consul-mesh-gateway.yaml
```

Or use scripts:
```bash
bash scripts/02-install-consul-eks.sh
bash scripts/03-install-consul-lke.sh
```

---

### Step 4 — Establish Consul Cluster Peering

Consul cluster peering enables services in different clusters (and clouds) to discover and communicate with each other securely via mTLS through the mesh gateways.

**On EKS — create peering acceptor (generates token):**
```bash
kubectl --context=<eks-ctx> apply -f - <<EOF
apiVersion: consul.hashicorp.com/v1alpha1
kind: PeeringAcceptor
metadata:
  name: lke
spec:
  peer:
    secret:
      name: "peering-token-lke"
      key: "data"
      backend: kubernetes
EOF

# Extract the token
kubectl --context=<eks-ctx> get secret peering-token-lke -o jsonpath='{.data.data}'
```

**On LKE — create peering dialer (uses token):**
```bash
# Copy token secret to LKE
kubectl --context=<lke-ctx> create secret generic peering-token-eks \
  --from-literal=data="<BASE64_TOKEN>"

kubectl --context=<lke-ctx> apply -f - <<EOF
apiVersion: consul.hashicorp.com/v1alpha1
kind: PeeringDialer
metadata:
  name: eks
spec:
  peer:
    secret:
      name: "peering-token-eks"
      key: "data"
      backend: kubernetes
EOF
```

Or use the automated script:
```bash
EKS_CONTEXT=<eks-ctx> LKE_CONTEXT=<lke-ctx> bash scripts/04-setup-peering.sh
```

---

### Step 5 — Export shippingservice from LKE

On the **LKE cluster**, export `shippingservice` so EKS can reach it:

```bash
kubectl --context=<lke-ctx> apply -f kubernetes/exported-service.yaml
```

Apply **ServiceIntentions** on LKE to allow EKS frontend traffic:
```bash
kubectl --context=<lke-ctx> apply -f kubernetes/intentions.yaml
```

Apply **ServiceResolver** on EKS to configure failover to LKE:
```bash
kubectl --context=<eks-ctx> apply -f kubernetes/service-resolver.yaml
```

---

### Step 6 — Deploy Online Boutique on EKS

```bash
kubectl --context=<eks-ctx> apply -f kubernetes/config-consul.yaml

kubectl get pods
kubectl get svc frontend-external
```

Access the shop at the `frontend-external` LoadBalancer IP/hostname.

Or use the script:
```bash
bash scripts/05-deploy-microservices.sh
```

---

### Step 7 — Test Failover

```bash
# Scale down shippingservice on EKS to simulate outage
kubectl scale deployment shippingservice --replicas=0

# Wait ~15s — Consul detects failure and routes to LKE
# Refresh the Online Boutique frontend and verify checkout still works

# Restore shippingservice
kubectl scale deployment shippingservice --replicas=1
```

Or use the automated failover test:
```bash
bash scripts/06-test-failover.sh
```

---

## Key Consul Concepts Used

| Concept | File | Purpose |
|---------|------|---------|
| Consul Helm values | `kubernetes/consul-values.yaml` | Deploy Consul with TLS, peering, mesh gateway |
| Mesh config | `kubernetes/consul-mesh-gateway.yaml` | Route peering through mesh gateways |
| Cluster Peering | Step 4 commands | Connect EKS and LKE Consul datacenters |
| ExportedServices | `kubernetes/exported-service.yaml` | Make LKE's shippingservice visible to EKS |
| ServiceIntentions | `kubernetes/intentions.yaml` | Authorize EKS → LKE service traffic |
| ServiceResolver | `kubernetes/service-resolver.yaml` | Define failover to LKE peer |
| Connect Inject | annotations in `config-consul.yaml` | Sidecar proxy injection per pod |

---

## Online Boutique Microservices

| Service | Language | Port | Description |
|---------|----------|------|-------------|
| frontend | Go | 8080 | Web UI — exposed via LoadBalancer |
| checkoutservice | Go | 5050 | Orchestrates checkout flow |
| productcatalogservice | Go | 3550 | Product catalogue |
| cartservice | C# | 7070 | Shopping cart (uses Redis) |
| currencyservice | Node.js | 7000 | Currency conversion |
| paymentservice | Node.js | 50051 | Payment processing |
| shippingservice | Go | 50051 | Shipping quotes — **failover target** |
| emailservice | Python | 8080 | Order confirmation emails |
| recommendationservice | Python | 8080 | Product recommendations |
| adservice | Java | 9555 | Advertisements |
| redis-cart | Redis | 6379 | Cart session storage |

---

## Required Consul Ports

| Port | Protocol | Purpose |
|------|----------|---------|
| 8300 | TCP | Server RPC |
| 8301 | TCP/UDP | Serf LAN gossip |
| 8302 | TCP/UDP | Serf WAN gossip |
| 8443 | TCP | HTTPS API (TLS) |
| 8600 | TCP/UDP | DNS |
| 8502 | TCP | gRPC (xDS) |
| 21000–21255 | TCP | Envoy sidecar proxy listeners |

Reference: https://developer.hashicorp.com/consul/docs/reference/architecture/ports

---

## Helm Chart Reference

Full Consul Helm chart values reference:
https://developer.hashicorp.com/consul/docs/reference/k8s/helm

---

## Cleanup

To destroy all cloud resources and avoid ongoing charges:

```bash
bash scripts/07-cleanup.sh
```

Or manually:
```bash
# Remove Kubernetes resources
kubectl delete -f kubernetes/config-consul.yaml
helm uninstall consul -n consul

# Destroy AWS infrastructure
cd terraform
terraform destroy -var-file terraform.tfvars -auto-approve

# Delete LKE cluster via Linode Cloud Manager or CLI
linode-cli lke cluster-delete <CLUSTER_ID>
```

---

## References

- [Consul Crash Course — TechWorld with Nana (YouTube)](https://www.youtube.com/watch?v=s3I1kKKfjtQ)
- [Nana's GitLab repo](https://gitlab.com/twn-youtube/consul-crash-course)
- [Google Cloud Platform — Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo)
- [Consul Helm Chart Reference](https://developer.hashicorp.com/consul/docs/reference/k8s/helm)
- [Consul Required Ports](https://developer.hashicorp.com/consul/docs/reference/architecture/ports)
