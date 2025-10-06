#!/bin/bash
# 監視統合専用トラブルシューティング

echo "🔧 監視統合専用トラブルシューティング"
echo "==============================="

echo "=== 問題1: ServiceMonitor作成済みだがTarget未検出 ==="
echo "診断手順:"
echo "1. Prometheus設定確認"
kubectl get prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus -o yaml | grep -A 5 serviceMonitorNamespaceSelector

echo ""
echo "2. ServiceMonitorSelector確認"
kubectl get prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus -o yaml | grep -A 5 serviceMonitorSelector

echo ""
echo "3. ServiceMonitor ラベル確認"
kubectl get servicemonitor -n monitoring nvidia-dcgm-exporter -o yaml | grep -A 10 "labels:"

echo ""
echo "解決策: Prometheus設定更新"
echo "kubectl patch prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus --type='merge' -p='{\"spec\":{\"serviceMonitorNamespaceSelector\":{\"matchNames\":[\"monitoring\",\"gpu-operator\"]}}}'"

echo ""
echo "=== 問題2: DCGM Exporterメトリクス取得失敗 ==="
echo "診断手順:"
DCGM_POD=$(kubectl get pods -n gpu-operator -l app=nvidia-dcgm-exporter -o name | head -1 | cut -d/ -f2)
if [ -n "$DCGM_POD" ]; then
    echo "1. DCGM Pod状況確認"
    kubectl describe pods -n gpu-operator $DCGM_POD | grep -A 5 "Conditions:"
    
    echo ""
    echo "2. DCGM Service確認"
    kubectl get svc -n gpu-operator -l app=nvidia-dcgm-exporter -o yaml | grep -A 5 "spec:"
    
    echo ""
    echo "3. 直接接続テスト"
    kubectl exec -n gpu-operator $DCGM_POD -- curl -v localhost:9400/metrics | head -5 || echo "接続失敗"
fi

echo ""
echo "=== 問題3: GPU Operator Pod異常 ==="
echo "診断コマンド:"
echo "kubectl get pods -n gpu-operator"
echo "kubectl describe pods -n gpu-operator"
echo "kubectl logs -n gpu-operator <pod-name>"

echo ""
echo "解決策: GPU Operator再起動"
echo "helm upgrade gpu-operator nvidia/gpu-operator --namespace gpu-operator --values gpu-operator-values.yaml"

echo ""
echo "✅ 監視統合トラブルシューティング完了"
