#!/bin/bash
# ===========================================
# Kubernetes クラスター 再起動
# ===========================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/mycluster"

ansible all -i "$INVENTORY_PATH/hosts.yml" -m shell -a "systemctl restart containerd" --become
ansible all -i "$INVENTORY_PATH/hosts.yml" -m shell -a "systemctl restart kubelet" --become

echo "Containerd and kubelet have been restarted on all nodes."
