# Kubernetes Self-Healing and Probe Tuning

**CLO835 Project 15** · Aaron King · Student ID **040171092**

## Project goal

Demonstrate how Kubernetes startup, readiness and liveness probes keep an app healthy, and what goes wrong when they are tuned badly:

- Self-healing (liveness restarts a wedged container)
- Readiness gating (a failing pod is removed from the Service before it is killed)
- Startup protection (a slow boot is covered by the startup probe)
- CrashLoopBackOff diagnosis (a bad liveness probe, read from events)
- Probe tuning (computing time-to-kill and predicting outcomes)

## Architecture

One EC2 host (m5.large, Ubuntu 26.04, Learner Lab) built with Terraform. Docker on the host runs a 3-node **kind** cluster (1 control-plane, 2 workers). The app runs as 3 replicas behind a ClusterIP Service, and a curl pod inside the cluster sends traffic to it.

![Architecture diagram](docs/architecture.drawio.png)

## How to run it

Everything runs from this repository. The full step-by-step is in **[runbook.md](runbook.md)**:

1. **Host:** `cd infra && terraform init && terraform apply` creates the EC2 host. Its user data (`infra/host-init.sh`) installs Docker, kubectl and kind.
2. **Cluster:** SSH to the host, clone this repo, then run `./bootstrap.sh`. It creates the kind cluster, applies the manifests in order, and waits for the rollout.
3. **Demos:** follow runbook procedures 2–7.
4. **Tear down:** `terraform destroy` from `infra/`.

## Probe settings (good Deployment)

| Probe | period | timeout | failureThreshold | Result |
|---|---|---|---|---|
| startup | 5 s | 3 s | 30 | 150 s boot budget |
| readiness | 5 s | 1 s | 2 | out of the Service after ~10 s |
| liveness | 10 s | 3 s | 3 | restarted after ~30 s |

Time-to-kill ≈ initialDelaySeconds + failureThreshold × periodSeconds. Predictions and observed results are in [predictions.md](predictions.md).

## The app

A small Flask app (`app/`) with knobs set through a ConfigMap:

| Setting | Effect |
|---|---|
| `STARTUP_DELAY_SECONDS` | sleeps before serving, to simulate a slow boot |
| `HEALTHZ_LATENCY_MS` | slows `/healthz`, to test probe timeouts |
| `STUDENT_ID` | printed in every response |

Endpoints: `/` (hello, plus the pod name), `/healthz` (probe target), and `/wedge` (makes `/healthz` return 500 until the container restarts).

Image: `aaronkingtech/flaky-040171092:v2`, built and pushed to Docker Hub by GitHub Actions (`.github/workflows/build.yml`) on every push to `main`.

## Repository structure

| Path | Purpose |
|---|---|
| `app/` | Flask app and Dockerfile |
| `manifests/` | namespace, ConfigMap, Service, Deployment, curl pod, and `90-bad-liveness.yaml` for the anti-demo |
| `infra/` | Terraform for the EC2 host (adapted from the CLO835 Week03 Terraform) |
| `bootstrap.sh` | creates the kind cluster and deploys everything |
| `kind-config.yaml` | 1 control-plane + 2 workers |
| `runbook.md` | step-by-step procedures |
| `predictions.md` | probe arithmetic and predicted vs. observed outcomes |
| `evidence/` | transcripts from the demo runs |