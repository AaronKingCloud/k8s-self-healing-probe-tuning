# Project Notes

## Readiness Probe

Purpose:
Determines whether a pod should receive traffic.

When it fails:
- Pod stays running
- Pod removed from Service endpoints
- Container is NOT restarted

## Liveness Probe

Purpose:
Determines whether a container should be restarted.

When it fails:
- Kubernetes restarts container
- Restart count increases

## Wedge Test

Observed sequence:

1. Pod healthy
2. POST /wedge
3. Readiness failed
4. Pod became 0/1 Ready
5. Liveness failed
6. Container restarted
7. Pod became 1/1 Ready


## Probe Observations

Readiness failure observed first:

flaky-040171092-867778c474-gzqxq   0/1 Running   0

The pod remained running but was no longer Ready.

Liveness failure observed second:

flaky-040171092-867778c474-gzqxq   0/1 Running   1

Restart count increased.

Recovery observed third:

flaky-040171092-867778c474-gzqxq   1/1 Running   1

Container restarted and returned to healthy status.

Conclusion:

Readiness removes traffic.

Liveness restarts containers.

## Difference Between Readiness and Liveness

Readiness:
- Controls Service traffic
- Does not restart containers
- Failed pod can still run

Liveness:
- Controls container restart
- Indicates application health
- Increases restart count

Observed proof:

Ready 1/1
↓

Ready 0/1

↓

Restart count increased

Readiness happened first.
Restart happened later.

## Current Startup Probe

startupProbe:
  httpGet:
    path: /healthz
    port: 8080
  periodSeconds: 5
  failureThreshold: 24

Calculation:

24 × 5 = 120 seconds

This allows the application up to 120 seconds to start before Kubernetes considers startup failed.

## Probe Responsibilities

Startup Probe
- Protects slow-starting applications
- Disables readiness and liveness until startup succeeds

Readiness Probe
- Controls Service traffic
- Does not restart containers

Liveness Probe
- Restarts unhealthy containers
- Increases restart count

## Startup Probe Test

Configuration:

STARTUP_DELAY_SECONDS=90

startupProbe:
  periodSeconds: 5
  failureThreshold: 24

Arithmetic:

24 × 5 = 120 seconds

Expected:

The pod should be allowed up to 120 seconds to start.
A 90-second startup delay should succeed without restarts.

Observed:

Pod started as:

0/1 Running   0

remained:

0/1 Running   0

for approximately 90 seconds

then became:

1/1 Running   0

Verification:

kubectl exec ... env

returned:

STARTUP_DELAY_SECONDS=90

Conclusion:

startupProbe successfully prevented liveness and readiness from evaluating the application during startup.
The application completed a 90-second startup with restart count remaining at 0.

## Important Lesson

Changing a ConfigMap file locally does not change the ConfigMap in the cluster.

Required steps:

1. kubectl apply -f 10-configmap.yaml
2. kubectl rollout restart deployment/flaky-040171092
3. Verify new pods received updated values

Environment variables are copied into containers at startup.
Updating the ConfigMap does not change existing container environment variables.

## Anti-Demo Prediction

Configuration:

HEALTHZ_LATENCY_MS=2000

Bad Liveness Probe:

periodSeconds: 1
timeoutSeconds: 1
failureThreshold: 1

Prediction:

The application is healthy and will continue functioning.

However /healthz requires approximately 2 seconds to respond.

The liveness probe allows only 1 second before timing out.

Because failureThreshold is 1, a single timeout will trigger a restart.

Expected result:

Pods enter a restart loop and eventually CrashLoopBackOff even though the application itself is healthy.

## Bad Probe Demonstration

Configuration:

HEALTHZ_LATENCY_MS=2000

Probe timeout:

timeoutSeconds=1

Observed:

Startup probe timed out before /healthz responded.

Evidence:

Startup probe failed:
context deadline exceeded

Container flaky-app failed startup probe, will be restarted

Result:

CrashLoopBackOff

Conclusion:

The application was healthy.

The probe configuration was incorrect.

Kubernetes repeatedly restarted a healthy application because the health check timeout was too aggressive.

## Port Forward Troubleshooting

Port 8080 was already occupied by Docker Desktop services.

Port-forwarding was moved to:

localhost:18080

to avoid conflicts.

Verification:

http://localhost:18080/healthz

returned:

ok 040171092