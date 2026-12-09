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
| 1 | Baseline (good spec) | 0 | 0 | none | none - all probes pass | Ready, 0 restarts | 3/3 `1/1 Running`, 0 restarts; bootstrap 1m12s. All pods landed on one worker (fixed after: node wait + spread rule) |
| 2 | Wedge one pod | 0 | 0 | none | readiness 2 × 5 = 10 s (removed from endpoints); liveness 3 × 10 = 30 s (restart) | 1 restart, back to Ready; 0 failed curl requests | Removed from endpoints ~10 s; liveness kill ~30 s; restarted ~60 s (v1 ignored SIGTERM: +30 s grace); RESTARTS 1; 0 REQUEST FAILED |
| 3 | Slow start | 90 | 0 | none | startup 30 × 5 = 150 s > 90 s boot - not killed | 0/1 Running ~90 s, then Ready, 0 restarts | Each new pod 0/1 ~90 s then 1/1; startup probe failed x18 (budget 30); 0 restarts; rollout 4m47s |
| 4 | Anti-demo (90-bad-liveness) | 15 | 0 | no startup; liveness 1/1/1 | liveness 0 + 1 × 1 = ~1 s, app still booting | restart loop - CrashLoopBackOff, never Ready | v1: CrashLoopBackOff as predicted, BUT pod survived the 30 s SIGTERM grace, went Ready at 15 s, and the rollout replaced 2 of 3 good pods (1 REQUEST FAILED). Fixed in v2; re-test pending |
| 5 | Practice A | 200 | 0 | none | startup 30 × 5 = 150 s < 200 s boot - killed at ~150 s | restart loop - never Ready | not run |
| 6 | Practice B | 0 | 2000 | none | none - startup/liveness pass (2 s < 3 s), readiness fails (2 s > 1 s) | never Ready, never killed, 0 restarts | 1 new pod 0/1 Running, 0 restarts after 2 m; readiness timeout x24; no liveness failures; rollout stalled, old pods kept serving |
| 7 | Practice C | 0 | 2000 | liveness timeout 1 | liveness 3 × 10 = ~30 s after startup (2 s > 1 s) | restart loop - CrashLoopBackOff, never Ready | not run |
| 8 | Instructor twist | | | | | | |
| 9 | Instructor twist (spare) | | | | | | |

Observed = run of 2026-12-08 on the EC2 host, image v1. Raw transcripts: `evidence/run-2026-12-08/`. Row 4 will be re-run on image v2 (SIGTERM fix).