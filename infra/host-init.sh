#!/bin/bash
# Project 15 - Self-healing and probe tuning (student 040171092)
# Host setup for the kind cluster. Runs once as root via EC2 user_data.
#
# Based on the CLO835 Week03 host bootstrap by M. Sojoudian.
# Installs Docker Engine, kubectl and kind, and raises the inotify limits
# so a 3-node kind cluster can start. No sudo needed: user_data runs as root.

set -eux
export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y ca-certificates curl

install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  > /etc/apt/sources.list.d/docker.list

apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

systemctl enable --now docker
usermod -aG docker ubuntu

# kubectl: latest stable release, installed to /usr/local/bin
KUBECTL_VERSION=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
install -m 0755 /tmp/kubectl /usr/local/bin/kubectl

# kind: latest release binary, installed to /usr/local/bin
curl -fsSLo /tmp/kind https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-amd64
install -m 0755 /tmp/kind /usr/local/bin/kind

# inotify limits: kind runs every node as a container, and the default
# limits are too low for 3 nodes (pods fail with "too many open files").
# Written to sysctl.d so they survive a reboot.
cat > /etc/sysctl.d/99-kind.conf <<'EOF'
fs.inotify.max_user_watches = 524288
fs.inotify.max_user_instances = 512
EOF
sysctl --system

cat > /etc/motd <<'MOTD'

  CLO835 Project 15 - Self-healing and probe tuning (040171092)
  -------------------------------------------------------------
  Docker, kind and kubectl are installed.

  Check first:   docker version && kind version && kubectl version --client
  Then:          git clone https://github.com/AaronKingCloud/k8s-self-healing-probe-tuning.git
                 cd k8s-self-healing-probe-tuning && ./bootstrap.sh

MOTD
