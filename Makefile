REGISTRY ?= aubenint
IMAGE_NAME ?= thumbnail-generator
TAG ?= v0.0.1
APP_DIR ?= ./app
DOCKERFILE ?= $(APP_DIR)/Dockerfile

# Variables for Kubernetes / Helm
CLUSTER_NAME ?= cogent-cluster
NAMESPACE ?= thumbnail-generator
RELEASE_NAME ?= thumbnail-generator
CHART_PATH ?= ./charts/thumbnail-generator
KIND_CONFIG ?= ./infrastructure/kind-config.yaml
API_LOCAL_PORT ?= 3000
TEST_IMAGE ?= $(APP_DIR)/src/test/images/good_image_400x400.png
SAVE_THUMBNAIL ?= false

# Variables for Observability (kube-prometheus-stack)
MONITORING_NAMESPACE ?= monitoring
PROM_RELEASE_NAME ?= kube-prometheus-stack
prometheus ?= false

.PHONY: help build unit-test publish clean cluster-create load-image monitoring-setup deploy platform-setup port-forward-prometheus port-forward-grafana test-all test-api

help: ## Show this help message
	@echo "Usage: make [target]"
	@echo ""
	@echo "Targets:"
	@fgrep -h "##" $(MAKEFILE_LIST) | fgrep -v fgrep | sed -e 's/\\$$//' | sed -e 's/##//'

build: ## Build the Docker image
	docker build -t $(REGISTRY)/$(IMAGE_NAME):$(TAG) -f $(DOCKERFILE) $(APP_DIR)

unit-test: ## Run local Node.js unit tests via Jest
	cd $(APP_DIR) && npm ci && npm run test

publish: build ## Push the local Docker image tag to Docker Hub
	@echo "Pushing image $(REGISTRY)/$(IMAGE_NAME):$(TAG) to Docker Hub..."
	docker push $(REGISTRY)/$(IMAGE_NAME):$(TAG)

clean: ## Remove local Docker image and delete Kind cluster
	docker rmi $(REGISTRY)/$(IMAGE_NAME):$(TAG) || true
	kind delete cluster --name $(CLUSTER_NAME) || true

cluster-create: ## Delete existing cluster if it exists and create a fresh Kind cluster
	@echo "Checking for existing Kind cluster '$(CLUSTER_NAME)'..."
	@if kind get clusters | grep -q "^$(CLUSTER_NAME)$$" ; then \
		echo "Found existing cluster '$(CLUSTER_NAME)'. Deleting it for a clean setup..." ; \
		kind delete cluster --name $(CLUSTER_NAME) ; \
	fi
	@echo "Creating fresh Kind cluster '$(CLUSTER_NAME)'..."
	@if [ -f "$(KIND_CONFIG)" ]; then \
		kind create cluster --name $(CLUSTER_NAME) --config $(KIND_CONFIG); \
	else \
		kind create cluster --name $(CLUSTER_NAME); \
	fi

load-image: ## Load local Docker image into Kind
	@echo "Loading local image into Kind..."
	kind load docker-image $(REGISTRY)/$(IMAGE_NAME):$(TAG) --name $(CLUSTER_NAME)

monitoring-setup: ## Install kube-prometheus-stack (Prometheus, Alertmanager, Grafana)
	@echo "Adding prometheus-community Helm repo..."
	helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
	helm repo update >/dev/null
	@echo "Installing kube-prometheus-stack in namespace '$(MONITORING_NAMESPACE)'..."
	helm upgrade --install $(PROM_RELEASE_NAME) prometheus-community/kube-prometheus-stack \
		--namespace $(MONITORING_NAMESPACE) \
		--create-namespace \
		--set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=false \
		--set prometheus.prometheusSpec.ruleSelectorNilUsesHelmValues=false \
		--set grafana.adminPassword=admin

deploy: ## Deploy the Helm chart and wait for workloads to stabilize
	@echo "Deploying Helm chart to namespace '$(NAMESPACE)'..."
	helm upgrade --install $(RELEASE_NAME) $(CHART_PATH) \
		--namespace $(NAMESPACE) \
		--create-namespace \
		--set image.repository=$(REGISTRY)/$(IMAGE_NAME) \
		--set image.tag=$(TAG)
	@echo "Waiting for stateful dependencies and deployments to stabilize..."
	kubectl rollout status statefulset/$(RELEASE_NAME)-mongodb -n $(NAMESPACE) --timeout=120s
	kubectl rollout status statefulset/$(RELEASE_NAME)-minio -n $(NAMESPACE) --timeout=120s
	kubectl wait --for=condition=available --timeout=120s deployment/$(RELEASE_NAME)-api -n $(NAMESPACE)
	kubectl wait --for=condition=available --timeout=120s deployment/$(RELEASE_NAME)-worker -n $(NAMESPACE)

platform-setup: build cluster-create load-image $(if $(filter true,$(prometheus)),monitoring-setup) deploy ## Full clean setup (pass prometheus=true to install kube-prometheus-stack)

port-forward-prometheus: ## Port-forward Prometheus UI to http://localhost:9090
	kubectl port-forward -n $(MONITORING_NAMESPACE) svc/$(PROM_RELEASE_NAME)-kube-prome-prometheus 9090:9090

port-forward-grafana: ## Port-forward Grafana UI to http://localhost:3001 (admin/admin)
	kubectl port-forward -n $(MONITORING_NAMESPACE) svc/$(PROM_RELEASE_NAME)-grafana 3001:80

test-all: SAVE_THUMBNAIL := true
test-all: test-api ## Run all Kubernetes infrastructure integration tests and download the generated thumbnail

# Macro for handling safe port-forwarding pipelines
# Usage: $(call run-k8s-test, service_suffix, target_port, local_port, command)
define run-k8s-test
	@echo "Starting port-forward tunnel for $(1)..."
	kubectl port-forward -n $(NAMESPACE) svc/$(RELEASE_NAME)-$(1) $(3):$(2) > /dev/null 2>&1 & \
	PF_PID=$$!; \
	trap 'kill $$PF_PID >/dev/null 2>&1 || true' EXIT; \
	sleep 1.5; \
	$(4)
endef

test-api: ## Port-forward API service, upload a test image, and poll until thumbnail is ready
	$(call run-k8s-test,api,3000,$(API_LOCAL_PORT), \
		RESP=$$(curl -s -X POST http://localhost:$(API_LOCAL_PORT)/thumbnail -F "file=@$(TEST_IMAGE)"); \
		echo "POST response: $$RESP"; \
		JOB_ID=$$(echo "$$RESP" | node -e "const d = JSON.parse(require('fs').readFileSync(0,'utf8')); console.log(d.data?.job_id || '');"); \
		if [ -z "$$JOB_ID" ]; then echo "Failed to extract job ID"; exit 1; fi; \
		echo "Created job: $$JOB_ID"; \
		for i in 1 2 3 4 5 6 7 8; do \
			STATUS_RESP=$$(curl -s http://localhost:$(API_LOCAL_PORT)/thumbnail/$$JOB_ID); \
			STATUS=$$(echo "$$STATUS_RESP" | node -e "const d = JSON.parse(require('fs').readFileSync(0,'utf8')); console.log(d.data?.status || '');"); \
			echo "Poll $$i: status=$$STATUS"; \
			if [ "$$STATUS" != "waiting" ] && [ "$$STATUS" != "processing" ]; then \
				echo "$$STATUS_RESP"; \
				break; \
			fi; \
			sleep 2; \
		done; \
		if [ "$(SAVE_THUMBNAIL)" = "true" ]; then \
			curl -s -o "thumbnail_$$JOB_ID.png" http://localhost:$(API_LOCAL_PORT)/thumbnail/$$JOB_ID/image && \
			echo "Saved thumbnail_$$JOB_ID.png"; \
		else \
			curl -sI http://localhost:$(API_LOCAL_PORT)/thumbnail/$$JOB_ID/image | head -n 1; \
		fi \
	)