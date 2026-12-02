# CrashLoopBackOff Caused by Probe Misconfiguration

## Objective

Demonstrate that an incorrectly configured health probe can cause Kubernetes to repeatedly restart a healthy application.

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
STARTUP_DELAY_SECONDS: "0"
HEALTHZ_LATENCY_MS: "2000"
```

Application behavior:

```text
/healthz response time ≈ 2 seconds
```

---

## Intentionally Misconfigured Probe

```yaml
startupProbe:
  httpGet:
    path: /healthz
    port: 8080
  timeoutSeconds: 1
  periodSeconds: 5
  failureThreshold: 24
```

Because the startup probe waits only one second for a response, it times out before the application finishes responding.

---

## Prediction

Expected health endpoint latency:

```text
~2000 ms
```

Probe timeout:

```text
1000 ms
```

Since:

```text
2000 ms > 1000 ms
```

the probe should fail repeatedly.

Expected result:

```text
Container restarts
↓
Increasing restart count
↓
CrashLoopBackOff
```

while the application itself remains functional.

---

## Procedure

Update ConfigMap:

```bash
kubectl apply -f manifests/10-configmap.yaml
```

Apply the intentionally misconfigured Deployment:

```bash
kubectl apply -f manifests/90-bad-liveness.yaml
```

Monitor pod status:

```bash
kubectl get pods -n probes-040171092 -w
```

Inspect pod details:

```bash
kubectl describe pod -n probes-040171092 <pod-name>
```

---

## Results

Observed pod:

```text
flaky-040171092-f554cb9b-dmhhd
```

Observed restart progression:

```text
Restart Count: 1
Restart Count: 2
Restart Count: 3
...
Restart Count: 14
```

Observed pod state:

```text
CrashLoopBackOff
```

Pod description reported:

```text
Startup probe failed:
context deadline exceeded
(Client.Timeout exceeded while awaiting headers)
```

and:

```text
Container flaky-app failed startup probe, will be restarted
```

and:

```text
Back-off restarting failed container
```

---

## Root Cause Analysis

The application was not crashing.

The probe configuration was too aggressive.

The application required approximately:

```text
2 seconds
```

to respond to `/healthz`.

The startup probe waited only:

```text
1 second
```

before timing out.

As a result, Kubernetes repeatedly interpreted a healthy application as unhealthy and restarted the container.

---

## Conclusion

This test demonstrates that incorrect probe configuration can cause Kubernetes to continuously restart healthy workloads.

The observed CrashLoopBackOff condition was caused by probe timeouts rather than application failure.

Probe settings must be selected based on realistic application startup and response characteristics rather than ideal conditions.