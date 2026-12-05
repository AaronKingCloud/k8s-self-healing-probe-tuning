# Probe Predictions - 040171092

## Quick reference

- Time-to-kill ≈ initialDelaySeconds + failureThreshold × periodSeconds
- Startup budget = failureThreshold × periodSeconds (app must finish booting inside it, or startup kills it)
- Latency rule: if /healthz latency > a probe's timeoutSeconds, that probe fails every check
- Startup / liveness failure = container restart. Readiness failure = no traffic, no restart.
- Current good probes:
  - startup:   period 5,  timeout 3, threshold 30  → 150 s budget
  - readiness: period 5,  timeout 1, threshold 2   → out of endpoints after ~10 s
  - liveness:  period 10, timeout 3, threshold 3   → killed after ~30 s

## Predictions

| # | Scenario | STARTUP_DELAY_SECONDS | HEALTHZ_LATENCY_MS | Probe changes | Computed time-to-kill | Predicted outcome | Observed |
|---|---|---|---|---|---|---|---|
| 1 | Baseline (good spec) | 0 | 0 | none | none - all probes pass | Ready, 0 restarts | |
| 2 | Wedge one pod | 0 | 0 | none | readiness 2 × 5 = 10 s (removed from endpoints); liveness 3 × 10 = 30 s (restart) | 1 restart, back to Ready; 0 failed curl requests | |
| 3 | Slow start | 90 | 0 | none | startup 30 × 5 = 150 s > 90 s boot - not killed | 0/1 Running ~90 s, then Ready, 0 restarts | |
| 4 | Anti-demo (90-bad-liveness) | 15 | 0 | no startup; liveness 1/1/1 | liveness 0 + 1 × 1 = ~1 s, app still booting | restart loop - CrashLoopBackOff, never Ready | |
| 5 | Practice A | 200 | 0 | none | startup 30 × 5 = 150 s < 200 s boot - killed at ~150 s | restart loop - never Ready | |
| 6 | Practice B | 0 | 2000 | none | none - startup/liveness pass (2 s < 3 s), readiness fails (2 s > 1 s) | never Ready, never killed, 0 restarts | |
| 7 | Practice C | 0 | 2000 | liveness timeout 1 | liveness 3 × 10 = ~30 s after startup (2 s > 1 s) | restart loop - CrashLoopBackOff, never Ready | |
| 8 | Instructor twist | | | | | | |
| 9 | Instructor twist (spare) | | | | | | |