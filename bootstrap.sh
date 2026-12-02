#!/bin/bash

# Exit immediately if any command fails.
# This prevents partial deployments and partial cluster creation.
set -e

# Check for an existing kind cluster.
# If the cluster already exists, delete it to ensure a clean deployment.
echo "Checking for existing kind cluster..."

if kind get clusters | grep -q "probe-040171092"; then
    echo "Existing kind cluster 'probe-040171092' found. Deleting it..."
    kind delete cluster --name probe-040171092
    echo "Existing cluster deleted."
fi

# Create the three-node kind cluster defined in kind-config.yaml.
# The cluster contains one control-plane node and two worker nodes.
echo "Creating kind cluster..."
kind create cluster --name probe-040171092 --config kind-config.yaml

# Confirm cluster creation.
echo "Cluster created successfully."

# Load the locally-built Docker image into all kind nodes.
# This avoids requiring Docker Hub for deployment.
echo "Loading Docker image into kind cluster..."
kind load docker-image flaky-app:v1 --name probe-040171092

# Confirm image loading.
echo "Docker image loaded."

# Create the project namespace.
# All project resources are deployed into this namespace.
echo "Creating namespace..."
kubectl apply -f manifests/00-namespace.yaml

# Create the ConfigMap containing application configuration.
# These values become environment variables inside the Flask containers.
echo "Creating ConfigMap..."
kubectl apply -f manifests/10-configmap.yaml

# Create the Deployment.
# The Deployment maintains three application replicas.
echo "Creating Deployment..."
kubectl apply -f manifests/20-deployment.yaml

# Create the ClusterIP Service.
# The Service provides stable service discovery and load balancing.
echo "Creating Service..."
kubectl apply -f manifests/30-service.yaml

# Create the curl pod.
# The curl pod is used for in-cluster connectivity testing.
echo "Creating curl pod..."
kubectl apply -f manifests/40-curl-040171092.yaml

# Wait for the Deployment rollout to complete.
# This confirms that the application becomes available successfully.
echo "Waiting for Deployment rollout..."
kubectl rollout status deployment/flaky-040171092 -n probes-040171092

# Wait for the curl pod to become Ready.
echo "Waiting for curl pod..."
kubectl wait \
  --for=condition=Ready \
  pod/curl-040171092 \
  -n probes-040171092 \
  --timeout=120s

# Display application pod status.
echo ""
echo "=== Pods ==="
kubectl get pods -n probes-040171092

# Display service information.
echo ""
echo "=== Services ==="
kubectl get svc -n probes-040171092

# Display cluster node information.
echo ""
echo "=== Nodes ==="
kubectl get nodes

# Indicate successful completion.
echo ""
echo "Bootstrap completed successfully."