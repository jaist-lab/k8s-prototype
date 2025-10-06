#!/bin/bash
# gpu-health-check.sh - 定期実行推奨

echo "🏥 GPU環境ヘルスチェック"
echo "======================"

# 自動検出状況確認
echo "=== 自動検出状況 ==="
GPU_NODES=$(kubectl get nodes -l feature.node.kubernetes.io/pci-10de.present=true --no-headers | wc -l)
echo "GPU自動検出ノード数: $GPU_NODES"

GPU_PODS=$(kubectl get pods -n gpu-operator --no-headers | grep Running | wc -l)
echo "GPU Operator Pod動作数: $GPU_PODS"

TOTAL_GPUS=$(kubectl get nodes -o jsonpath='{.items[*].status.allocatable.nvidia\.com/gpu}' | sed 's/ /+/g' | bc 2>/dev/null || echo "計算不可")
echo "利用可能GPU総数: $TOTAL_GPUS"

# 異常検出
if [ "$GPU_NODES" -eq 0 ]; then
    echo "⚠️ 警告: GPUノードが自動検出されていません"
fi

if [ "$GPU_PODS" -lt 4 ]; then
    echo "⚠️ 警告: GPU Operator Podの一部が動作していません"
fi

echo ""
echo "📊 現在のGPU使用状況:"
kubectl top nodes 2>/dev/null | grep -E "(dlcsv1|dlcsv2)" || echo "メトリクス取得不可"
