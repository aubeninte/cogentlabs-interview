# Cogent Labs Interview - Aurelien Benoist

## Prerequisites

Before running any command, please ensure the following tools are installed on your machine:
- [Docker](https://docs.docker.com/get-docker/)
- [Kind](https://kind.sigs.k8s.io/)
- [Helm](https://helm.sh/)
- [kubectl](https://kubernetes.io/docs/reference/kubectl/)
- `make`, `curl`, and `node` (used for JSON parsing in E2E test scripts)
- [Terraform](https://developer.hashicorp.com/terraform/downloads) (`>= 1.13.0`, for AWS provisioning)
- `aws` CLI (for EKS deployment)

## Application and Structure

The given app processes images uploads async into 100x100 thumbnails:
- API: Stateless HTTP service handling image upload - `POST /thumbnail`, status polling - `GET /thumbnail/:id`, and retrieval - `GET /thumbnail/:id/image`. Originally the code wasn't exposing any metrics or health check, added and exposed `/healthz` and `/metrics`.
- Worker: Stateless worker using mongodb and sharp to resize and process the image and upload it to an object storage. Originally the code wasn't exposing any metrics or health check, added and exposed `/healthz` and `/metrics`.
- Database - MongoDB: Store job metadata and act as the job queue. Deployed as a `StatefulSet` for local testing - toggleable (`mongodb.enabled: false`) to point to an external MongoDB deployment in AWS or using an MongoDB operator in production onprem.
- Object Storage - minIO/S3: Stores original uploads and generated thumbnails. Deployed as a MinIO `StatefulSet` locally - toggleable (`minio.enabled: false`) to use AWS S3 in production.

The repo follows the below structure:

```text
.
├── Makefile                               -> Local build, Kind, Helm, observability, and E2E test automation
├── README.md                              -> Setup guide, architecture, SLIs, trade-offs, and improvements
├── app/                                   -> Node.js/TypeScript API & Worker, Dockerfile, and Prometheus metrics
├── charts/thumbnail-generator/            -> Umbrella Helm chart for Kubernetes deployment
│   ├── Chart.yaml
│   ├── values.yaml
│   └── templates/                         -> API, Worker, MongoDB, MinIO, HPA, PDB, ServiceMonitor, PrometheusRule
└── infrastructure/                        -> AWS Infrastructure as Code (Terraform)
    ├── environments/
    │   ├── nonprod/                       -> NonProd Terraform root module and variables
    │   └── prod/                          -> Prod Terraform root module and variables
    └── modules/
        ├── eks/                           -> Reusable EKS cluster module wrapper (with IRSA enabled)
        └── s3/                            -> Reusable S3 bucket module (encryption, public access block, versioning)
```

## Platform Setup & Quick Start

Run the following to view all available automation targets:

```bash
$ make help
```

### Configuration & Variable

You can override any Makefile variable at runtime (_e.g._ `make platform-setup TAG=v0.0.2 prometheus=true`):

| **Variable**           | **Default**                    | **Description**                                               |
|------------------------|--------------------------------|---------------------------------------------------------------|
| `REGISTRY`             | `aubenint`                     | Container registry namespace                                  |
| `IMAGE_NAME`           | `thumbnail-generator`          | Application container image name                              |
| `TAG`                  | `v0.0.1`                       | Image tag used for builds and deployments - Can be used in CI |
| `CLUSTER_NAME`         | `cogent-cluster`               | Local Kind cluster name                                       |
| `NAMESPACE`            | `thumbnail-generator`          | Target namespace for the application                          |
| `RELEASE_NAME`         | `thumbnail-generator`          | Helm release name                                             |
| `CHART_PATH`           | `./charts/thumbnail-generator` | Path to the Helm chart                                        |
| `API_LOCAL_PORT`       | `3000`                         | Local port for API port-forwarding                            |
| `prometheus`           | `false`                        | Set to true to install kube-prometheus-stack before deploying |
| `MONITORING_NAMESPACE` | `monitoring`                   | Namespace for Prometheus, Alertmanager, and Grafana           |

### Local Kind Setup

These commands automate building the image, creating a fresh Kind cluster, loading the image, and deploying the Helm chart:

```bash
# Local setup with MinIO, MongoDB and thumbnail-generator
$ make platform-setup

# Full local setup with MinIO, MongoDB and thumbnail-generator and the kube-prom stack
$ make platform-setup prometheus=true
```

Run the end-to-end integration test (port-forwards the API, uploads a test image, polls until processing completes, and downloads the generated 100x100 thumbnail):

```bash
# Test the API Response
$ make test-api

Starting port-forward tunnel for api...
[...]
POST response: {"data":{"job_id":"d7ad5771-09d3-4242-8d3f-5e88e30fbbe8"}}
Created job: d7ad5771-09d3-4242-8d3f-5e88e30fbbe8
Poll 1: status=waiting
Poll 2: status=complete
{"data":{"_id":"d7ad5771-09d3-4242-8d3f-5e88e30fbbe8","filename":"d7ad5771-09d3-4242-8d3f-5e88e30fbbe8.png","originalFilename":"good_image_400x400.png","status":"complete","thumbnailFilename":"100px_d7ad5771-09d3-4242-8d3f-5e88e30fbbe8.png","thumbnailLink":"http://thumbnail-generator-minio:9000/thumbnails/100px_d7ad5771-09d3-4242-8d3f-5e88e30fbbe8.png?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=someaccesskey%2F20261204%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Date=20261204T080217Z&X-Amz-Expires=604800&X-Amz-SignedHeaders=host&X-Amz-Signature=3f8b8f0f83d7aa6f207818c255747e229e941d0eb00872728d740e69c6ddea11"}}
HTTP/1.1 200 OK

# Test the API Response and download the generated 100x100 thumbnail
$ make test-all

Starting port-forward tunnel for api...
[...]
POST response: {"data":{"job_id":"207d573b-3092-47ea-92d4-88d1c1950383"}}
Created job: 207d573b-3092-47ea-92d4-88d1c1950383
Poll 1: status=waiting
Poll 2: status=complete
{"data":{"_id":"207d573b-3092-47ea-92d4-88d1c1950383","filename":"207d573b-3092-47ea-92d4-88d1c1950383.png","originalFilename":"good_image_400x400.png","status":"complete","thumbnailFilename":"100px_207d573b-3092-47ea-92d4-88d1c1950383.png","thumbnailLink":"http://thumbnail-generator-minio:9000/thumbnails/100px_207d573b-3092-47ea-92d4-88d1c1950383.png?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=someaccesskey%2F20261204%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Date=20261204T080317Z&X-Amz-Expires=604800&X-Amz-SignedHeaders=host&X-Amz-Signature=966879c9f759c39d945e4cda2a605d6e5f55f99a378f6e7754109ca9e3ded75e"}}
Saved thumbnail_207d573b-3092-47ea-92d4-88d1c1950383.png
```

**NOTE**: On slow network, the worker can become available before mongodb is fully up and running which could cause a `400 BAD Request` when running the test commands. The fix is to restart the worker pods `kubectl rollout restart deployment thumbnail-generator-worker -n thumbnail-generator`. This will require a fix in the code to exit with a exit code different than 0 or some health check that can be discussed.


If deployed with prometheus=true, inspect live targets, metrics, and alert rules:

```bash
$ make port-forward-prometheus   # http://localhost:9090 (/targets and /alerts)
$ make port-forward-grafana      # http://localhost:3001 (admin / admin)
```

Build and publish the image (refer to [Configuration & Variable](#configuration--variable)):

```bash
$ make build
$ make publish
```

Tear down the local cluster and image:

```bash
$ make clean
```

### Deploying to an Existing Cluster

A pre-built, instrumented container image is already published on Docker Hub (`aubenint/thumbnail-generator:v0.0.1`) and ready to deploy directly to EKS (or any other existing cluster) without building locally.

With a valid `kubectl` context, deploy via Helm while swapping in-cluster MinIO/MongoDB for AWS S3 and an external/AWS-hosted MongoDB instance (discussed in trade-offs):

```bash
$ helm upgrade --install thumbnail-generator ./charts/thumbnail-generator \
  --namespace thumbnail-generator --create-namespace \
  --set image.repository=aubenint/thumbnail-generator \
  --set image.tag=v0.0.1 \
  --set minio.enabled=false \
  --set minio.externalEndpoint=s3.ap-northeast-1.amazonaws.com \
  --set minio.useSsl=true \
  --set mongodb.enabled=false \
  --set mongodb.externalUrl="<MONGODB_CONNECTION_URI>"
```

## Terraform Deliverables

The `infrastructure/` directory provides a modular Terraform layout for provisioning AWS infrastructure (eks and s3) across isolated nonprod and prod environments.

Each environment is its own root module calling shared modules in infrastructure/modules/, keeping state, sizing, and rollout cadence isolated:

- eks module: Wraps `terraform-aws-modules/eks/aws` with IRSA (enable_irsa = true) and managed node groups. prod locks down the API endpoint (`cluster_endpoint_public_access = false`) and scales across 3 AZs.
- s3 module: Provisions an environment-specific bucket with public access blocked, AES-256 encryption, prod versioning enabled, and `force_destroy` disabled in prod.

To provision an environment - after updating `vpc_id` and `subnet_ids` in `_env_config.auto.tfvars`:

```bash
$ cd infrastructure/environments/nonprod
$ terraform init
$ terraform plan
$ terraform apply
```

For production, remote state and locking should be configured in an encrypted S3 backend (using native S3 lockfiles or DynamoDB):

```hcl
backend "s3" {
  bucket         = "thumbnail-generator-terraform-state"
  key            = "prod/eks/terraform.tfstate"
  region         = "ap-northeast-1"
  dynamodb_table = "terraform-locks"
  encrypt        = true
}
```

## Observability

Both `api` and `worker` are instrumented with `prom-client` (default Node.js runtime metrics + custom RED and job-processing metrics). When kube-prometheus-stack is present, the Helm chart automatically renders `ServiceMonitor` and `PrometheusRule` resources.

| **SLI**                        | **Prometheus Metric**                                        | **Target SLO** | **Alert Rule**                |
|--------------------------------|--------------------------------------------------------------|----------------|-------------------------------|
| **API Availability**           | `http_requests_total{status!~"5.."}  /  http_requests_total` | 99.9% non-5xx  | 5xx error rate > 5% for 5m    |
| **API Latency**                | `http_request_duration_seconds_bucket (p95)`                 | < 500ms        | p95 latency > 1s for 5m       |
| **Job Processing Reliability** | `thumbnail_jobs_processed_total{status="success"} / total`   | 99.5% success  | Job failure rate > 5% for 5m  |
| **Job Processing Duration**    | `thumbnail_job_duration_seconds_bucket (p95)`                | < 5s           | p95 job duration > 10s for 5m |

## Operational Concerns & Trade-offs

### TL;DR

- StatefulSets vs. Managed Services / Operators: Packaging MongoDB and MinIO as StatefulSets keeps local Kind setup self-contained. In production, MinIO should be swapped for AWS S3, and MongoDB should either be hosted directly in AWS (e.g., MongoDB Atlas on AWS) or managed via a Kubernetes Operator (e.g., MongoDB Community / Percona Operator) for automated failover, replica sets, and upgrades.
- Terraform State & Networking: Remote state locking and a dedicated VPC module were omitted so the IaC stays concise and runnable without bootstrapping AWS prerequisites.
- Secrets Management: Credentials are passed via Helm values into Kubernetes Secrets for local development. Production should never store secrets in Helm values or Git -> Should use External Secret Operator.
- Probe Tuning: MongoDB's mongosh readiness probe uses timeoutSeconds: 5 and initialDelaySeconds: 10 to avoid false-positive probe timeouts under constrained Kind CPU limits when running alongside kube-prometheus-stack.
- Monorepo Layout: app/, charts/, and infrastructure/ live together for easy review. At scale, separating application code from platform/GitOps configuration decouples release cycles and infrastructure deployment.

### Production Improvements

#### Autoscaling (Implementation & Testing)

- API Scaling (HPA/KEDA): Currently configured on CPU utilization; extend with custom Prometheus metrics (RPS or p95 latency) via prometheus-adapter.
- Worker Scaling (HPA/KEDA): CPU is a lagging signal for async queues. Deploy KEDA with a ScaledObject querying MongoDB (Agenda's pending job count) to scale worker replicas based on queue depth, with a cooldownPeriod to prevent flapping.
- Node Scaling (Karpenter): Replace static EKS Managed Node Groups with Karpenter to provision right-sized EC2 nodes.
- Testing: Run a targeted load test to verify the above scaling implementation.

#### Cost Analysis & Monitoring

- In-Cluster Attribution: Deploy OpenCost or Kubecost integrated with Prometheus to track CPU, memory, and storage costs per namespace and workload (api vs. worker).
- Cloud Billing: Enable AWS Cost & Usage Reports (CUR) with EKS Split Cost Allocation Data and enforce consistent Terraform tags (Project, Environment). Use AWS tagging to attribute cost.
- Optimization: Run worker pods on Spot instances via Karpenter, right-size requests/limits using VPA in recommendation mode, and configure S3 Lifecycle rules to expire or tier older thumbnails.

#### Backups & Data Durability

- Object Storage (S3): Versioning is enabled for prod; add Cross-Region Replication (CRR) and Object Lock for disaster recovery.
- Cluster State: Use Velero for scheduled backups of Kubernetes manifests and PersistentVolumes.
- Database: Use S3 to store periodic MongoDB backup if deployed via operator.

#### Security Hardening

- Secrets: Deploy External Secrets Operator (ESO) to sync credentials from AWS Secrets Manager (or HashiCorp Vault) into Kubernetes Secrets with automatic rotation.
- Zero Static AWS Keys: Use IRSA (OIDC provider is already enabled in the EKS module) or EKS Pod Identity so api and worker pods authenticate to S3 via short-lived IAM roles.
- Runtime & Network: Enforce Kubernetes Pod Security Standards (restricted), run containers as non-root with readOnlyRootFilesystem: true, drop Linux capabilities, and apply default-deny NetworkPolicy rules (e.g., via Cilium) so only api and worker can reach MongoDB.
- Container Image Hardening: Refactor the `Dockerfile` into a multi-stage build (a `builder` stage for TypeScript compilation and native dependencies, and a minimal `runner` stage based on a distroless Node.js image) to eliminate shells, package managers, and build tools from the runtime image, reducing image size and CVE attack surface.


#### CI/CD & GitOps

- CI Pipeline: Reuse the existing Makefile targets (make unit-test, make platform-setup, make test-all) directly in GitHub Actions / GitLab CI on every PR. Add automated security scanning: Wiz for example and terraform check and linting.
- GitOps Delivery: Replace imperative helm upgrade deploys with ArgoCD, promoting immutable image digests from nonprod to prod via Git pull requests.