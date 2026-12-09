# Runbook - Project 15: Self-healing and probe tuning
### Aaron King - 040171092

Host setup runs on your own machine (anything with Terraform, AWS credentials and SSH). Everything from procedure 0 on runs on the EC2 host, from the repository root, in a bash terminal.

## Host setup (once per Learner Lab session)

### Prerequisites (your own machine)

- Terraform, git and an SSH client installed
- Learner Lab started; AWS credentials from **AWS Details > AWS CLI** pasted into `~/.aws/credentials`
- An EC2 key pair in **us-east-1** (EC2 > Key Pairs), with the `.pem` downloaded and locked down: `chmod 400 <your-key.pem>`

### Create the EC2 host with Terraform from this repo

```bash
git clone https://github.com/AaronKingCloud/k8s-self-healing-probe-tuning.git
cd k8s-self-healing-probe-tuning/infra
terraform init
terraform apply          # enter the key pair name, then yes
terraform output         # note public_ip
ssh -i <your-key.pem> ubuntu@<public_ip>
```

`infra/` (adapted from the CLO835 Week03 Terraform) builds one m5.large Ubuntu 26.04 host. Its user data (`infra/host-init.sh`) installs Docker Engine, kubectl and kind, adds ubuntu to the docker group, and raises the inotify limits for a 3-node kind cluster.

### On the EC2 host: wait for setup, then verify the tools

```bash
cloud-init status --wait     # blocks until host-init.sh finishes; expect "status: done"
docker version
kind version
kubectl version --client
sysctl fs.inotify.max_user_watches fs.inotify.max_user_instances   # expect 524288 and 512
```

### Get the project on the host

```bash
git clone https://github.com/AaronKingCloud/k8s-self-healing-probe-tuning.git
cd k8s-self-healing-probe-tuning
```

### Tear down (end of session, on your own machine)

```bash
cd k8s-self-healing-probe-tuning/infra
terraform destroy        # enter the key pair name, then yes
```

## 0. Set variables (once per terminal)

```bash
NS=probes-040171092
DEP=flaky-040171092
SVC=flaky-svc-040171092
CURL=curl-040171092
```

Run this in every terminal you open, including the one you ran `bootstrap.sh` from. If a variable is empty, kubectl reads the next flag as the namespace and fails with `namespaces "-l" not found`.

---

## 1. Bootstrap from a clean host

```bash
./bootstrap.sh
kubectl get pods -n $NS -w
```

Expected: 3 pods `flaky-040171092-...` reach `1/1 Running` with 0 restarts, plus `curl-040171092` Running. Press Ctrl+C to stop watching.

> Say: "The Bootstrap creates a 3-node kind cluster, applies the manifests in order, and waits for the rollout. From this, I expect 3 flaky pods to reach 1/1 Ready with 0 restarts, plus the curl pod is Running, all within about a minute and a half"

---

## 2. Prove readiness gates traffic

### 2a. Start the curl loop (terminal 2, leave running)

```bash
kubectl exec -n $NS $CURL -- sh -c 'while true; do curl -s -m 2 http://flaky-svc-040171092:8080/ || echo "REQUEST FAILED"; sleep 1; done'
```

Expected: `hello from 040171092 pod=<name>` every second, with the pod name rotating.

### 2b. Watch the Service endpoints (terminal 3, leave running)

```bash
kubectl get endpoints $SVC -n $NS -w
```

Expected: 3 pod IPs on port 8080. (kubectl may print a deprecation warning for Endpoints; it still works.)

Detailed view showing each endpoint's ready condition:

```bash
kubectl get endpointslices -n $NS -l kubernetes.io/service-name=$SVC -o yaml | grep -E "addresses|- 10\.|ready:"
```

### 2c. Path 1 - wedge a pod (see procedure 3)

Expected: the wedged pod's IP disappears from the endpoints after ~10 s (readiness 2 × 5 s), liveness restarts it at ~30 s (3 × 10 s), and the IP comes back once it is Ready. The curl loop never prints REQUEST FAILED. The app exits as soon as it gets SIGTERM (image v2), so the restart happens right away; with v1 it ignored SIGTERM and the restart took a further 30 s (the grace period).

> Say: "When I wedge this pod, its /healthz starts returning 500. After 10 seconds, readiness fails twice (2 x 5), so its IP drops off the endpoints, and the Service stops sending it traffic. Liveness keeps failing and restarts the container after about 30 seconds (3 x 10). Once it's Ready again, the IP comes back. Traffic was removed for 20s before the kill, so the curl loop shouldn't print REQUEST FAILED."

### 2d. Path 2 - raise HEALTHZ_LATENCY_MS to 2000

```bash
kubectl create configmap flaky-config-040171092 -n $NS \
  --from-literal=STARTUP_DELAY_SECONDS=0 \
  --from-literal=HEALTHZ_LATENCY_MS=2000 \
  --from-literal=STUDENT_ID=040171092 \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl rollout restart deployment/$DEP -n $NS
kubectl get pods -n $NS -w
```

Expected: one new pod stays `0/1 Running` with 0 restarts (readiness fails, 2 s > 1 s; liveness passes, 2 s < 3 s). Only one, because a rolling update adds 1 extra pod (maxSurge) and waits for it to be Ready before replacing anything. The rollout stalls, and the 3 old pods keep serving. Reset with procedure 7.

> Say: "Now /healthz takes 2s. Readiness has a 1s timeout, so it will fail every time, and the new pod never gets to become Ready or start receiving traffic. Liveness and startup have a 3s timeout, so they pass, and nothing gets restarted. I expect the new pod to be 0/1 Running with 0 restarts indefinitely. Never Ready, but never killed. Unlike with the wedge, this won't heal itself, the slowness isn't something a restart can fix."

---

## 3. Wedge a pod and watch liveness restart it

### 3a. Pick one pod and find its IP

```bash
POD=$(kubectl get pods -n $NS -l app=$DEP -o jsonpath='{.items[0].metadata.name}')
IP=$(kubectl get pod $POD -n $NS -o jsonpath='{.status.podIP}')
echo "$POD $IP"
```

### 3b. Watch pods (terminal 4, leave running)

```bash
kubectl get pods -n $NS -w
```

### 3c. Wedge it

```bash
kubectl exec -n $NS $CURL -- curl -s -X POST http://$IP:8080/wedge
```

Expected: JSON with `"status":"wedged"`, your ID and the pod name. The pod goes `0/1` after ~10 s, and its RESTARTS goes from 0 to 1 at ~30 s, then `1/1` again.

### 3d. Prove it from events and the restart count

```bash
kubectl describe pod $POD -n $NS | tail -15
kubectl get pod $POD -n $NS -o jsonpath='{.status.containerStatuses[0].restartCount}{"\n"}'
```

Expected events: `Readiness probe failed: HTTP probe failed with statuscode: 500`, `Liveness probe failed: HTTP probe failed with statuscode: 500`, `Container flaky-app failed liveness probe, will be restarted`. Restart count: `1`.

> Say: "Wedging one specific pod through its IP, so you will know which one breaks, it should go to 0/1 at about 10s when readiness gives up, then at 30s liveness kills the container and RESTARTS goes from 0 to 1. The wedge only lives in the memory, so the restarted container comes up healthy and returns to 1/1. So, I expect Readiness probe failed and Liveness probe failed with code 500, then the failed liveness probe will be restarted."

---

## 4. Change the startup delay

```bash
kubectl create configmap flaky-config-040171092 -n $NS \
  --from-literal=STARTUP_DELAY_SECONDS=90 \
  --from-literal=HEALTHZ_LATENCY_MS=0 \
  --from-literal=STUDENT_ID=040171092 \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl rollout restart deployment/$DEP -n $NS
kubectl get pods -n $NS -w
```

In another terminal:

```bash
kubectl rollout status deployment/$DEP -n $NS --timeout=600s
```

Expected: each new pod stays `0/1 Running`, 0 restarts, for ~90 s, then `1/1`. Old pods keep serving until the new ones are Ready. `kubectl logs <new-pod> -n $NS` shows `Starting application with 90s startup delay`.

Always include all three keys, including STUDENT_ID. `kubectl apply` replaces the whole ConfigMap, so a missing key is deleted.

> Say: "I'm setting the STARTUP_DELAY_SECONDS to 90, a ConfigMap is only read into environment variables when a container starts, so I need a rollout restart for the pods to update. The startup budget is 150s, since 90s fits, I expect each new pod to sit at 0/1 Running with 0 restarts for about 90s, then become Ready. Liveness and readiness are held back until startup succeeds, and the old pods keep serving the whole time."

---

## 5. Compute time-to-kill

Formula: Time-to-kill ≈ initialDelaySeconds + failureThreshold x periodSeconds | Failures must be consecutive, a successful check resets count to 0 | For the startup probe, same formula gives the boot budget, so the app must start answering before it runs out, or startup will kill the container

Worked example: Liveness: initialDelaySeconds 0, periodSeconds 10, failureThreshold 3 | 0 + 3 x 10 = 30s from wedge to restart

How timeoutSeconds interacts with a slow endpoint: Each check waits at most timeoutSeconds for reply, slower replies count as failures, even though the app is healthy | If /healthz latency is longer than probe's timeout, the probe fails every single check, and its time-to-kill becomes the formula above, ending in a restart from startup or liveness, or no traffic from readiness | latency 2000ms vs readiness 1s fails, unlike startup and liveness 3s which would pass, so that gives never Ready, never killed | A slow-but-passing endpoint doesn't change the time-to-kill, it only matters once latency goes over the timeout

---

## 6. Run the anti-demo

### 6a. Prove the app is healthy with a 15 s boot on the good spec

```bash
kubectl create configmap flaky-config-040171092 -n $NS \
  --from-literal=STARTUP_DELAY_SECONDS=15 \
  --from-literal=HEALTHZ_LATENCY_MS=0 \
  --from-literal=STUDENT_ID=040171092 \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl rollout restart deployment/$DEP -n $NS
kubectl rollout status deployment/$DEP -n $NS --timeout=300s
kubectl get pods -n $NS
```

Expected: 3/3 Ready, 0 restarts.

### 6b. Apply the bad liveness probe (same ConfigMap)

```bash
kubectl apply -f manifests/90-bad-liveness.yaml
kubectl get pods -n $NS -w
```

Expected: **one** new pod appears; it is killed by liveness within ~1–2 s, before its 15 s boot finishes, so it is never Ready. Its RESTARTS keeps climbing and its STATUS shows `CrashLoopBackOff`. The rolling update only replaces an old pod once a new one is Ready, so the 3 old pods keep serving and the curl loop keeps working. (Needs image v2: before the app handled SIGTERM, the bad pod lived through the 30 s grace period, became Ready at 15 s, and the rollout replaced the good pods, which caused a real outage on 2026-12-08.)

### 6c. Read the cause from events

```bash
BAD=$(kubectl get pods -n $NS -l app=$DEP --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1:].metadata.name}')
kubectl describe pod $BAD -n $NS | tail -15
kubectl get events -n $NS --sort-by=.lastTimestamp | tail -20
```

Expected: `Liveness probe failed: ... connection refused`, `Container flaky-app failed liveness probe, will be restarted`, `Back-off restarting failed container`.

> Say First: "Before the anti-demo, the app is healthy. With a 15s boot on the good spec, the startup probe covers easily, so it should be 3/3 Ready with no restarts."

> Say Second: "Now applying the bad manifest, with the same app and ConfigMap, only the probe changes. There's no startup probe, and liveness checks every second with a 1s timeout and will give up after 1 failure. The app is sleeping for 15s, so the first check gets connection refused and the container is killed after about a second. Each restart sleeps again and gets killed again, so I expect the restart count to keep climbing and the pod to show CrashLoopBackOff. The old pods stay, because a rolling update only removes them once a new pod is Ready."

> Say Third: "The app itself isn't broken, so the events should blame the probe. I'm looking for a 'Liveness probe failed... connection refused', then 'Container flaky-app failed liveness probe, will be restarted', then 'Back-off restarting failed container', which is the CrashLoopBackOff."

---

## 7. Recover

```bash
kubectl create configmap flaky-config-040171092 -n $NS \
  --from-literal=STARTUP_DELAY_SECONDS=0 \
  --from-literal=HEALTHZ_LATENCY_MS=0 \
  --from-literal=STUDENT_ID=040171092 \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f manifests/30-deployment.yaml
kubectl rollout restart deployment/$DEP -n $NS
kubectl rollout status deployment/$DEP -n $NS --timeout=300s
kubectl get pods -n $NS
```

Expected: 3/3 `1/1 Running`, no pod in CrashLoopBackOff.

Rule of thumb for liveness: The Liveness probe should be the slowest to give up because Readiness should finish probing first, if Liveness went off first then it would be killed before Readiness got to check, so the pod is removed from the Service before it is killed, so no traffic hits a restarting container. Readiness is at 2 x 5 = 10s while Liveness is at 3 x 10 = 30s, so it finishes checking if it is ready while Liveness checks if it is live. Also, Liveness shouldn't be managing the boot time, the Startup Probe should be covering that, or Liveness will kill before given the time needed to startup. And finally, Liveness timeoutSeconds should be longer than the slowest normal /healthz reply, otherwise a slow but healthy app would get killed as well.

> Say: "Resetting the ConfigMap to 0 and re-applying the good Deployment. The startup probe is back and liveness returns to 3 x 10, so I expect a normal rollout to 3/3 Ready with 0 restarts on the new pods."