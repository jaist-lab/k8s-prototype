#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"

sudo cp /etc/kubernetes/admin.conf ~/.kube/config
sudo chown jaist-lab:jaist-lab ~/.kube/config

echo "# 2. 基本診断実行（必須）"
"$SCRIPT_DIR/cluster-diagnostics.sh"

# echo "# 3. 必要に応じて最小限修復(DNS設定修正)"
# "$SCRIPT_DIR/deploy/dns-config-fix.sh"

echo "# 3. ヘルスチェック"
echo "ヘルスチェックを実行します。"
# node check
kubectl get nodes
kubectl get pods --all-namespaces
"$SCRIPT_DIR/health-check.sh"


