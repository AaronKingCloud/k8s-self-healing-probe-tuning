# Startup Probe Validation

## Objective

Validate that a correctly configured startup probe allows a slow-starting application to initialize without being restarted by Kubernetes.

---

## Environment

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

---

## Configuration

ConfigMap:

```yaml
STARTUP_DELAY_SECONDS: "90"
HEALTHZ_LATENCY_MS: "0"
```

Startup Probe:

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

The startup probe allows:

```text
24 failures × 5 seconds = 120 seconds
```

The application startup delay is:

```text
90 seconds
```

Since:

```text
90 seconds < 120 seconds
```

the application should complete initialization before the startup probe reaches its failure threshold.

---

## Prediction

The pod should:

1. Enter a Running state but remain not Ready.
2. Remain in a `0/1 Ready` state during startup.
3. Complete initialization without container restarts.
4. Transition to `1/1 Ready` after startup completes.

Expected restart count:

```text
0
```

---

## Procedure

Update the ConfigMap:

```bash
kubectl apply -f manifests/10-configmap.yaml
```

Restart the Deployment:

```bash
kubectl rollout restart deployment/flaky-040171092 -n probes-040171092
```

Monitor pod state:

```bash
kubectl get pods -n probes-040171092 -w
```

Verify environment variables:

```bash
kubectl exec -n probes-040171092 <pod-name> -- env | findstr STARTUP
```

---

## Results

Verified environment variable:

```text
STARTUP_DELAY_SECONDS=90
```

Observed pod lifecycle:

```text
0/1 Running   0 restarts
```

followed by:

```text
1/1 Running   0 restarts
```

No pod restarts were observed during startup.

---

## Conclusion

The startup probe functioned as intended.

The application required approximately 90 seconds to initialize and successfully reached Ready state with a restart count of zero.

This demonstrates that the startup probe prevented premature failure detection during application initialization and allowed the workload to become healthy before readiness and liveness evaluation began.