#!/bin/bash
set -euo pipefail

echo "=== INSTALLING KUBERNETES CONTROL PLANE (v1.34) ==="

# Disable swap
sudo swapoff -a
sudo sed -i.bak '/ swap / s/^/#/' /etc/fstab

# Dependencies
sudo apt-get update
sudo apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release

# Kernel settings
sudo modprobe br_netfilter
cat <<EOF | sudo tee /etc/modules-load.d/k8s.conf
br_netfilter
EOF

cat <<EOF | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-ip6tables = 1
net.bridge.bridge-nf-call-iptables  = 1
net.ipv4.ip_forward                 = 1
EOF
sudo sysctl --system

# Containerd
sudo apt-get install -y containerd
sudo mkdir -p /etc/containerd
containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
sudo systemctl restart containerd
sudo systemctl enable containerd

# Kubernetes repo v1.34
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.34/deb/Release.key \
  | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.34/deb/ /" \
  | sudo tee /etc/apt/sources.list.d/kubernetes.list

# Install Kubernetes (PINNED)
K8S_VER="1.34.0-1.1"

sudo apt-get update
sudo apt-get install -y \
  kubelet=${K8S_VER} \
  kubeadm=${K8S_VER} \
  kubectl=${K8S_VER}

sudo apt-mark hold kubelet kubeadm kubectl

# Init cluster
sudo kubeadm init \
  --kubernetes-version v1.34.0 \
  --pod-network-cidr=10.244.0.0/16

# kubectl config
mkdir -p $HOME/.kube
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config

# Flannel
kubectl apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml

# Join command
JOIN_CMD=$(kubeadm token create --print-join-command)
echo "#!/bin/bash" | sudo tee /home/ubuntu/join-command.sh >/dev/null
echo "sudo ${JOIN_CMD}" | sudo tee -a /home/ubuntu/join-command.sh >/dev/null
sudo chmod +x /home/ubuntu/join-command.sh

echo "=== CONTROL PLANE READY (v1.34) ==="
