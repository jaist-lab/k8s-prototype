#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"

cd $SCRIPT_DIR

# クラスターのクリーンアップを実行
./cleanup/k8s-cleanup.sh
./cleanup/emergency-cleanup.sh

# 削除を確認
./cleanup/cleanup-verification.sh

cd $INVENTORY_PATH
mkdir ~/.kube/
