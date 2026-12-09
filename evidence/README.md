# Evidence

## run-2026-12-08/ — EC2 host, kind cluster, image v1

Raw terminal transcripts (captured with `tee` on the host). File numbers match runbook procedures.

| File | Procedure | Shows |
|---|---|---|
| 01-bootstrap.txt | 1 | Clean bootstrap, 3 nodes Ready, 3/3 pods, 1m12s |
| 02-curl-loop.txt | 2a | Requests through the Service for the whole session; 1 REQUEST FAILED, during the v1 anti-demo |
| 02-endpoints.txt | 2b | Endpoint IPs dropping and returning during the wedge |
| 02d-latency-*.txt | 2d | HEALTHZ_LATENCY_MS=2000: one pod never Ready, never restarted |
| 03-*.txt | 3 | Wedge: readiness + liveness failures, restart count 1 |
| 04-startup-*.txt | 4 | STARTUP_DELAY_SECONDS=90: startup probe failed x18 of 30, 0 restarts |
| 06*.txt | 6 | Anti-demo on v1: bad pod went Ready during the 30 s SIGTERM grace and replaced good pods (fixed in v2) |
| 07-recover.txt | 7 | Recovery to 3/3 Ready |

## old-local-runs/

Hand-written summaries from early local testing, before the EC2 setup. Kept for reference; superseded by the raw transcripts above.