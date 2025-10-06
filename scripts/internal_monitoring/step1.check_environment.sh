#!/bin/bash
# 前提条件確認スクリプト

echo "🔍 監視システム構築前提条件確認"
echo "============================"

echo "=== クラスタ状態確認 ==="
kubectl cluster-info
kubectl get nodes -o wide

echo ""
echo "=== GPU環境確認 ==="
kubectl get nodes -o custom-columns="NAME:.metadata.name,GPU:.status.allocatable.nvidia\.com/gpu" | grep -v '<none>'

echo ""
echo "=== DCGM Exporter確認 ==="
kubectl get pods -n gpu-operator | grep dcgm

echo ""
echo "=== 配置対象ノード確認（node101-104） ==="
kubectl get nodes node101 node102 node103 node104 node105 --show-labels | grep -E "(node101|node102|node103|node104|node105)"

echo ""
echo "=== Helm確認 ==="
helm version --short

echo ""
echo "✅ 前提条件確認完了"
