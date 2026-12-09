# Self-Healing Demonstration

## Objective

Demonstrate Kubernetes self-healing using readiness and liveness probes.

The application provides a fault injection endpoint:

```text
POST /wedge
```

which causes:

```text
/healthz
```

to return HTTP 500 until the application process restarts.

---

## Environment

Namespace:

```text
probes-040171092
```

Deployment:

```text
flaky-040171092
```

Replicas:

```text
3
```

---

## Initial State

Before fault injection:

```text
flaky-040171092-59ff857757-k67mc   1/1 Running   0
flaky-040171092-59ff857757-q9zgd   1/1 Running   0
flaky-040171092-59ff857757-r47ds   1/1 Running   0
```

All pods were healthy and reported:

```text
Ready = True
Restart Count = 0
```

---

## Fault Injection

A direct port-forward connection was established to a specific pod:

```bash
kubectl port-forward \
  -n probes-040171092 \
  flaky-040171092-59ff857757-k67mc \
  18080:8080
```

Health check verification:

```bash
http://localhost:18080/healthz
```

Response:

```text
ok 040171092
```

Inject fault:

```powershell
Invoke-RestMethod `
  -Uri http://localhost:18080/wedge `
  -Method POST
```

Response:

```text
status
------
wedged
```

---

## Observed Pod Lifecycle

Immediately after fault injection:

```text
flaky-040171092-59ff857757-k67mc   0/1 Running   0
```

The pod became:

```text
Not Ready
```

while:

```text
Restart Count remained 0
```

This indicates the readiness probe failed.

---

### Liveness Restart

The pod later transitioned to:

```text
flaky-040171092-59ff857757-k67mc   0/1 Running   1
```

The restart count increased from:

```text
0
```

to:

```text
1
```

This indicates that the liveness probe restarted the container.

---

### Recovery

The pod recovered and returned to:

```text
flaky-040171092-59ff857757-k67mc   1/1 Running   1
```

The restart count remained:

```text
1
```

indicating successful recovery after a single restart.

---

## Sequence Diagram

```text
Healthy Pod
(1/1 Running, Restart Count 0)

        ↓

POST /wedge

        ↓

Readiness Fails

        ↓

0/1 Running
Restart Count 0

        ↓

Liveness Fails

        ↓

0/1 Running
Restart Count 1

        ↓

Container Restart

        ↓

1/1 Running
Restart Count 1
```

---

## Analysis

The readiness probe detected application failure first.

Evidence:

```text
0/1 Running
Restart Count 0
```

This demonstrates:

```text
Readiness does not restart containers.
```

The liveness probe then detected continued failure.

Evidence:

```text
Restart Count increased from 0 to 1.
```

This demonstrates:

```text
Liveness restarts unhealthy containers.
```

The wedge condition existed only in application memory.

When Kubernetes restarted the container, process memory was cleared and the application returned to a healthy state.

---

## Conclusion

The self-healing behavior operated as designed:

1. The application was intentionally made unhealthy.
2. Readiness removed the pod from service traffic.
3. Liveness restarted the unhealthy container.
4. The application automatically recovered.
5. The pod returned to Ready state.

The demonstration confirms correct readiness and liveness probe behavior and validates Kubernetes self-healing capabilities.