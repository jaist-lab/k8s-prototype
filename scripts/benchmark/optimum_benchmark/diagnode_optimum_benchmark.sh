#!/bin/bash

echo "=== Optimum Benchmark 問題診断スクリプト ==="

# 1. PVC存在確認
echo "1. PVC存在確認"
if kubectl get pvc benchmark-results-pvc >/dev/null 2>&1; then
    echo "✅ PVC benchmark-results-pvc が存在します"
    kubectl get pvc benchmark-results-pvc
else
    echo "❌ PVC benchmark-results-pvc が存在しません"
    echo "PVCを作成します..."
    
    cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: benchmark-results-pvc
  namespace: default
  labels:
    app: optimum-benchmark
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 50Gi
  storageClassName: local-path
EOF
    
    echo "✅ PVC作成完了"
fi

echo -e "\n2. ノード情報確認"
echo "GPUを持つノード一覧:"
kubectl get nodes -o custom-columns=NAME:.metadata.name,GPU:.status.allocatable.'nvidia\.com/gpu' | grep -v '<none>'

echo "現在のノードラベル確認:"
kubectl get nodes --show-labels | grep -E "(dedicated|gpu)"

# GPUノードの特定と調査
GPU_NODES=$(kubectl get nodes -o json | jq -r '.items[] | select(.status.allocatable."nvidia.com/gpu" != null) | .metadata.name')

if [ -z "$GPU_NODES" ]; then
    echo "❌ GPUを持つノードが見つかりません"
    echo "NVIDIA Device Pluginの状態を確認してください"
    exit 1
fi

echo -e "\nGPUノード詳細:"
for node in $GPU_NODES; do
    echo "=== Node: $node ==="
    echo "GPU数: $(kubectl get node $node -o jsonpath='{.status.allocatable.nvidia\.com/gpu}')"
    echo "ラベル:"
    kubectl get node $node -o jsonpath='{.metadata.labels}' | jq .
    echo "Taint:"
    kubectl get node $node -o jsonpath='{.spec.taints}' | jq .
    echo ""
done

echo "3. 必要なTaint設定確認"
for node in $GPU_NODES; do
    if kubectl get node $node -o json | jq -e '.spec.taints[]? | select(.key=="dedicated" and .value=="gpu-compute")' >/dev/null; then
        echo "✅ $node には dedicated=gpu-compute:NoSchedule Taintが設定済み"
    else
        echo "❌ $node に dedicated=gpu-compute:NoSchedule Taintが未設定"
        read -p "$node に dedicated=gpu-compute:NoSchedule Taintを設定しますか? (y/N): " confirm
        if [[ $confirm =~ ^[Yy]$ ]]; then
            kubectl taint nodes $node dedicated=gpu-compute:NoSchedule
            echo "✅ Taint設定完了"
        fi
    fi
done

echo -e "\n4. Jobの再起動"
echo "設定変更後、Jobを再起動します..."
kubectl delete job optimum-benchmark-cuda-job --ignore-not-found=true
sleep 3

# Jobマニフェストが存在する場合は再適用
if [ -f "optimum-benchmark.yaml" ]; then
    kubectl apply -f optimum-benchmark.yaml
else
    echo "⚠️  Jobマニフェストファイルが見つかりません"
    echo "手動でJobを再作成してください"
fi

echo -e "\n5. 最終確認"
sleep 5
echo "Job状態:"
kubectl get job -l app=optimum-benchmark

echo -e "\nPod状態:"
kubectl get pod -l app=optimum-benchmark -o wide

echo -e "\nPVC状態:"
kubectl get pvc benchmark-results-pvc

echo -e "\n6. Pod詳細確認"
POD_NAME=$(kubectl get pod -l app=optimum-benchmark -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ ! -z "$POD_NAME" ]; then
    echo "Pod: $POD_NAME"
    kubectl describe pod $POD_NAME | grep -A 10 "Events:"
else
    echo "Podが見つかりません"
fi

echo -e "\n=== 診断完了 ==="
