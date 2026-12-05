# Project 15 Runbook
## CLO835 - Self-Healing and Probe Tuning
### Aaron King (040171092)

---

# Purpose

This runbook documents the procedures used to deploy, validate, troubleshoot, and recover the Project 15 Kubernetes environment.

The objective is to demonstrate:

- Startup probe behavior
- Readiness probe behavior
- Liveness probe behavior
- Self-healing through container restarts
- CrashLoopBackOff caused by probe misconfiguration
- Evidence-based troubleshooting using Kubernetes events

---

# Environment

Cluster:

```text
kind
```

Namespace:

```text
probes-040171092
```

Application:

```text
flaky-app:v1
```

Primary health endpoint:

```text
/healthz
```

Failure injection endpoint:

```text
/wedge
```

---

# Prerequisites

The following software must be installed and working before beginning deployment.

## Required Software

Docker:

```bash
docker --version
```

kubectl:

```bash
kubectl version --client
```

kind:

```bash
kind version
```

Git:

```bash
git --version
```

Python:

```bash
python --version
```

Expected:

```text
Docker installed
kubectl installed
kind installed
Git installed
Python 3.12+
```

---

## Verify Docker

Run:

```bash
docker run hello-world
```

Expected:

```text
Hello from Docker!
```

---

## Build Application Image

From the app directory:

```bash
cd app

docker build -t flaky-app:v1 .
```

Verify:

```bash
docker images
```

Expected:

```text
flaky-app:v1
```

---

# Cluster Creation

## Create Cluster

From repository root:

```bash
kind create cluster \
  --name probe-040171092 \
  --config kind-config.yaml
```

Verify:

```bash
kubectl get nodes
```

Expected:

```text
probe-040171092-control-plane
probe-040171092-worker
probe-040171092-worker2
```

All nodes should report:

```text
Ready
```

---

## Load Docker Image

```bash
kind load docker-image flaky-app:v1 --name probe-040171092
```

Expected:

```text
Image loaded successfully onto all nodes
```

---

# Application Deployment

Apply manifests in order:

```bash
kubectl apply -f manifests/00-namespace.yaml

kubectl apply -f manifests/10-configmap.yaml

kubectl apply -f manifests/20-service.yaml

kubectl apply -f manifests/30-deployment.yaml

kubectl apply -f manifests/40-curl-040171092.yaml
```

Verify deployment:

```bash
kubectl get all -n probes-040171092
```

Expected:

```text
Deployment exists
Service exists
3 application pods running
1 curl pod running
```

---

# Verify Service Connectivity

Execute curl from inside the cluster:

```bash
kubectl exec -n probes-040171092 curl-040171092 -- curl http://flaky-svc-040171092:8080/
```

Expected:

```text
hello from 040171092 pod=<pod-name>
```

Example:

```text
hello from 040171092 pod=flaky-040171092-74f7ffdf69-74ngw
```

This confirms:

- Kubernetes DNS resolution
- Service routing
- Pod-to-pod communication
- Deployment functionality

---

# Readiness Probe Demonstration

## Configuration

```yaml
readinessProbe:
  httpGet:
    path: /healthz
    port: 8080
  periodSeconds: 5
  failureThreshold: 2
```

---

## Verify Probe

```bash
kubectl describe deployment flaky-040171092 -n probes-040171092
```

Expected:

```text
Readiness:
http-get /healthz
```

---

## Purpose

The readiness probe determines whether a pod should receive traffic.

When readiness fails:

```text
Pod remains running.
Pod is removed from Service endpoints.
Container is NOT restarted.
```

---

# Liveness Probe Demonstration

## Configuration

```yaml
livenessProbe:
  httpGet:
    path: /healthz
    port: 8080
  periodSeconds: 10
  timeoutSeconds: 3
  failureThreshold: 3
```

---

## Port Forward

Identify a pod:

```bash
kubectl get pods -n probes-040171092
```

Forward traffic:

```bash
kubectl port-forward -n probes-040171092 <pod-name> 8080:8080
```

Example:

```bash
kubectl port-forward -n probes-040171092 flaky-040171092-867778c474-gzqxq 8080:8080
```

---

## Wedge Application

Open a second terminal:

```powershell
Invoke-RestMethod `
  -Uri http://localhost:8080/wedge `
  -Method POST
```

Expected:

```json
{
  "status": "wedged"
}
```

---

## Monitor Recovery

```bash
kubectl get pods -n probes-040171092 -w
```

Observed sequence:

```text
1/1 Running
```

↓

```text
0/1 Running
```

↓

```text
Restart Count = 1
```

↓

```text
1/1 Running
```

---

## Conclusion

Readiness failed first and removed the pod from traffic.

Liveness failed afterward and restarted the container.

Because wedge state was stored only in memory, restarting the container cleared the fault.

---

# Startup Probe Demonstration

## Configuration

```yaml
startupProbe:
  httpGet:
    path: /healthz
    port: 8080
  periodSeconds: 5
  failureThreshold: 24
```

---

## Startup Probe Arithmetic

Allowed startup time:

```text
24 failures × 5 seconds
=
120 seconds
```

---

## Configure Slow Startup

Update ConfigMap:

```yaml
STARTUP_DELAY_SECONDS: "90"
HEALTHZ_LATENCY_MS: "0"
```

Apply:

```bash
kubectl apply -f manifests/10-configmap.yaml
```

Restart deployment:

```bash
kubectl rollout restart deployment/flaky-040171092 -n probes-040171092
```

Verify environment variable:

```bash
kubectl exec -n probes-040171092 <pod-name> -- env | findstr STARTUP
```

Expected:

```text
STARTUP_DELAY_SECONDS=90
```

---

## Prediction

Application startup time:

```text
90 seconds
```

Maximum startup allowance:

```text
120 seconds
```

Expected result:

```text
Pod remains 0/1 Running
Restart count remains 0
Pod reaches 1/1 Running after startup
```

---

## Verification

Monitor:

```bash
kubectl get pods -n probes-040171092 -w
```

Observed:

```text
0/1 Running   0
```

↓

```text
1/1 Running   0
```

No startup-phase restarts occurred.

---

## Conclusion

The startup probe successfully protected the application during initialization and prevented liveness from restarting the container.

---

# Probe Misconfiguration Demonstration

## Objective

Demonstrate that incorrect probe settings can repeatedly restart a healthy application.

---

## Configure Slow Health Check

Update ConfigMap:

```yaml
STARTUP_DELAY_SECONDS: "0"
HEALTHZ_LATENCY_MS: "2000"
```

Apply:

```bash
kubectl apply -f manifests/10-configmap.yaml
```

---

## Apply Misconfigured Deployment

```bash
kubectl apply -f manifests/90-bad-liveness.yaml
```

Misconfigured probe:

```yaml
livenessProbe:
  httpGet:
    path: /healthz
    port: 8080

  periodSeconds: 1
  timeoutSeconds: 1
  failureThreshold: 1
```

---

## Prediction

Health endpoint latency:

```text
Approximately 2000 ms
```

Probe timeout:

```text
1000 ms
```

Expected:

```text
Probe timeout
↓
Container restart
↓
Increasing restart count
↓
CrashLoopBackOff
```

---

## Observe Failure

```bash
kubectl get pods -n probes-040171092 -w
```

Observed:

```text
Restart Count: 1

Restart Count: 2

Restart Count: 3

...

Restart Count: 14

CrashLoopBackOff
```

---

# CrashLoopBackOff Diagnosis

Inspect pod:

```bash
kubectl describe pod -n probes-040171092 <pod-name>
```

Observed state:

```text
CrashLoopBackOff
```

Observed events:

```text
Startup probe failed:
context deadline exceeded
(Client.Timeout exceeded while awaiting headers)
```

```text
Container flaky-app failed startup probe,
will be restarted
```

```text
Back-off restarting failed container
```

---

## Root Cause Analysis

The application remained healthy.

The probe definition was inappropriate for application behavior.

The application required:

```text
~2 seconds
```

to respond.

The probe allowed:

```text
1 second
```

before timing out.

As a result, Kubernetes repeatedly restarted a healthy workload.

---

# Event Analysis

View events:

```bash
kubectl get events -n probes-040171092 --sort-by=.lastTimestamp
```

Look for:

```text
Unhealthy
Killing
BackOff
```

These events identify why Kubernetes restarted the pod.

---

# Recovery Procedure

## Restore ConfigMap

Edit ConfigMap:

```yaml
STARTUP_DELAY_SECONDS: "0"
HEALTHZ_LATENCY_MS: "0"
```

Apply:

```bash
kubectl apply -f manifests/10-configmap.yaml
```

---

## Restore Good Deployment

Apply standard deployment:

```bash
kubectl apply -f manifests/30-deployment.yaml
```

Restart workload:

```bash
kubectl rollout restart deployment/flaky-040171092 -n probes-040171092
```

---

## Verify Recovery

```bash
kubectl get pods -n probes-040171092
```

Expected:

```text
1/1 Running
1/1 Running
1/1 Running
```

No pod should remain in:

```text
CrashLoopBackOff
```

---

# Cleanup Procedure

## Delete Namespace

```bash
kubectl delete namespace probes-040171092
```

Verify:

```bash
kubectl get ns
```

Expected:

```text
probes-040171092 no longer exists
```

---

## Delete Cluster

```bash
kind delete cluster --name probe-040171092
```

Expected:

```text
Deleted nodes:
probe-040171092-control-plane
probe-040171092-worker
probe-040171092-worker2
```

---

## Remove Docker Image (Optional)

```bash
docker rmi flaky-app:v1
```

Verify:

```bash
docker images
```

Expected:

```text
flaky-app:v1 no longer present
```

---

# Key Lessons Learned

## Readiness Probe

```text
Controls traffic routing.
Does not restart containers.
```

---

## Liveness Probe

```text
Restarts unhealthy containers.
```

---

## Startup Probe

```text
Protects slow-starting applications.
Disables readiness and liveness evaluation until startup succeeds.
```

---

## Probe Misconfiguration

```text
CrashLoopBackOff does not necessarily indicate application failure.

Healthy applications can enter CrashLoopBackOff due to incorrect probe settings.
```

---

## ConfigMap Updates

Updating a ConfigMap alone does not modify environment variables inside existing containers.

Required process:

```text
1. Apply ConfigMap
2. Restart Deployment
3. Verify recreated Pods
```

---

# Assumptions and Limitations

- Testing was performed using a local kind Kubernetes cluster.
- Health evaluation used HTTP probes targeting `/healthz`.
- Fault injection was performed using the `/wedge` endpoint.
- Demonstrations were validated using Kubernetes-native startup, readiness, and liveness probes.
- Application image used throughout testing was:

```text
flaky-app:v1
```

This runbook reflects the deployment procedures, validation steps, troubleshooting methods, and recovery actions successfully demonstrated during Project 15 testing.