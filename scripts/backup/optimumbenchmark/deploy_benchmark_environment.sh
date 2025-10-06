#!/bin/bash

# Step 1: 名前空間作成 Namespace作成
kubectl apply -f namespace.yaml

# ホストディレクトリ作成
kubectl debug node/dlcsv1 -it --image=busybox -- sh -c "
  mkdir -p /host/mnt/optimum-models
  mkdir -p /host/mnt/benchmark-results
  chmod 755 /host/mnt/optimum-models
  chmod 755 /host/mnt/benchmark-results
"

# Step 2: ストレージ設定 StorageClass作成
kubectl apply -f storage.yaml

# Step 3: ConfigMap適用
kubectl apply -f configmap.yaml

# Step 6: ダッシュボード起動
kubectl apply -f dashboard-config.yaml
kubectl apply -f dashboard-html.yaml
kubectl apply -f dashboard.yaml

# アクセス確認
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
echo "Dashboard: http://$NODE_IP:31888"

echo "ベンチマーク環境の構築が完了しました。"
