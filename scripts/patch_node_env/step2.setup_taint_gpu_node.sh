#!/bin/bash
# GPUノード専用化Taint設定スクリプト

echo "�� GPUノード専用化Taint設定"
echo "========================="

echo "=== Taint設定実行 ==="
echo "dlcsv1にGPU専用Taint設定中..."
kubectl taint node dlcsv1 dedicated=gpu-compute:NoSchedule --overwrite

echo "dlcsv2にGPU専用Taint設定中..."
kubectl taint node dlcsv2 dedicated=gpu-compute:NoSchedule --overwrite

if [ $? -eq 0 ]; then
    echo "✅ Taint設定完了"
else
    echo "❌ Taint設定失敗"
    exit 1
fi

echo ""
echo "=== 設定確認 ==="
echo "dlcsv1 Taint状況:"
kubectl get node dlcsv1 -o jsonpath='{.spec.taints[*]}' | jq . 2>/dev/null || kubectl describe node dlcsv1 | grep -A 3 Taints

echo ""
echo "dlcsv2 Taint状況:"
kubectl get node dlcsv2 -o jsonpath='{.spec.taints[*]}' | jq . 2>/dev/null || kubectl describe node dlcsv2 | grep -A 3 Taints

echo ""
echo "✅ GPUノード専用化Taint設定完了"
echo ""
echo "⚠️ 重要: NoScheduleは新規Podのみに影響します"
echo "💡 既存Podの移動にはStep 3の手順が必要です"
