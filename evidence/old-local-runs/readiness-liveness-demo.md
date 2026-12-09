# Readiness and Liveness Demo

Target Pod:

flaky-040171092-867778c474-gzqxq

Sequence observed:

1. Pod healthy (1/1 Ready)
2. POST /wedge
3. Readiness probe failed
4. Pod became 0/1 Ready
5. Liveness probe failed
6. Restart count increased from 0 to 1
7. Pod returned to 1/1 Ready

Observed output:

0/1 Running 0 Restarts

↓

0/1 Running 1 Restart

↓

1/1 Running 1 Restart

Conclusion:

Readiness removes traffic.

Liveness restarts containers.