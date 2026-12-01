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

flaky-apking1-867778c474-gzqxq   0/1 Running   0

The pod remained running but was no longer Ready.

Liveness failure observed second:

flaky-apking1-867778c474-gzqxq   0/1 Running   1

Restart count increased.

Recovery observed third:

flaky-apking1-867778c474-gzqxq   1/1 Running   1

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