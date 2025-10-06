#!/bin/bash
# GPU利用可能性確認スクリプト

echo "🔍 MLワークロード用GPU環境確認"
echo "============================="

# GPUリソース確認
echo "=== GPUリソース状況 ==="
kubectl get nodes dlcsv1 dlcsv2 -o json | \
  jq '.items[] | {name: .metadata.name, gpu: (.status.allocatable["nvidia.com/gpu"] // "0")}'

# GPU総数計算
TOTAL_GPUS=$(kubectl get nodes -o json | \
  jq -r '.items[] | select(.metadata.labels["workload-type"]=="gpu-compute") | .status.allocatable["nvidia.com/gpu"] // "0"' | \
  paste -sd+ | bc)

echo ""
echo "📊 利用可能GPU総数: $TOTAL_GPUS個"

if [ "$TOTAL_GPUS" -eq 0 ]; then
    echo "❌ GPUリソースが利用できません"
    echo "GPU Operatorの状況を確認してください"
    exit 1
fi

# Device Plugin Pod確認
echo ""
echo "=== Device Plugin状況 ==="
kubectl get pods -n gpu-operator -l app=nvidia-device-plugin-daemonset

# nvidia-smi動作確認
echo ""
echo "=== nvidia-smi動作確認 ==="
DEVICE_POD=$(kubectl get pods -n gpu-operator -l app=nvidia-device-plugin-daemonset --no-headers | head -1 | awk '{print $1}')
if [ -n "$DEVICE_POD" ]; then
    kubectl exec -n gpu-operator $DEVICE_POD -- nvidia-smi --query-gpu=name,memory.total --format=csv,noheader
else
    echo "Device Plugin Podが見つかりません"
    exit 1
fi

echo ""
