#!/bin/bash

echo "=== Optimum Benchmark デプロイスクリプト ==="

# 事前チェック
echo "1. 事前環境チェック"

# GPU Device Plugin確認
if ! kubectl get daemonset -n gpu-operator nvidia-device-plugin-daemonset >/dev/null 2>&1; then
    echo "❌ NVIDIA Device Plugin がインストールされていません"
    echo "前提条件として NVIDIA Device Plugin の導入が必要です"
    exit 1
fi

echo "✅ NVIDIA Device Plugin 確認完了"

# GPUノード確認
GPU_COUNT=$(kubectl get nodes -o json | jq -r '.items[] | select(.status.allocatable."nvidia.com/gpu" != null) | .metadata.name' | wc -l)
if [ "$GPU_COUNT" -eq 0 ]; then
    echo "❌ GPU搭載ノードが見つかりません"
    exit 1
fi

echo "✅ GPU搭載ノード数: $GPU_COUNT"

# StorageClass確認
if ! kubectl get storageclass local-path >/dev/null 2>&1; then
    echo "❌ local-path StorageClass が見つかりません"
    exit 1
fi
echo "✅ StorageClass local-path 確認完了"

# 2. 既存リソースクリーンアップ
echo -e "\n2. 既存リソースクリーンアップ"
kubectl delete job optimum-benchmark-cuda-job --ignore-not-found=true
kubectl delete pvc benchmark-results-pvc      --ignore-not-found=true
kubectl delete configmap optimum-benchmark-config --ignore-not-found=true

sleep 5

# 3. マニフェスト適用
echo -e "\n3. マニフェスト適用"
kubectl apply -f optimum-benchmark-configmap.yaml
kubectl apply -f optimum-benchmark-job.yaml

# 4. デプロイ状況確認
echo -e "\n4. デプロイ状況確認"
sleep 10

echo "Job状況:"
kubectl get job -l app=optimum-benchmark

echo -e "\nPod状況:"
kubectl get pod -l app=optimum-benchmark -o wide

echo -e "\nPVC状況:"
kubectl get pvc benchmark-results-pvc 

# 5. Pod詳細確認
echo -e "\n5. Pod詳細確認"
POD_NAME=$(kubectl get pod -l app=optimum-benchmark  --no-headers -o custom-columns=":metadata.name" 2>/dev/null | head -1)
if [ ! -z "$POD_NAME" ]; then
    echo "Pod: $POD_NAME"
    echo "Events:"
    kubectl describe pod $POD_NAME | grep -A 10 "Events:"
else
    echo "Podが見つかりません"
fi

echo -e "\n=== デプロイ完了 ==="
echo "ログ確認: kubectl logs -f job/optimum-benchmark-cuda-job " 
echo "状態確認: kubectl get job,pod,pvc -l app=optimum-benchmark "

kubectl logs -f job/optimum-benchmark-cuda-job 