#!/bin/bash
# 簡易修復スクリプト（修正版）

echo "🚨 簡易トラブルシューティング"
echo "=========================="

echo "問題の種類を選択してください:"
echo "1: GPU検出失敗"
echo "2: DCGM Exporter問題" 
echo "3: 監視統合失敗"
echo "4: 全体リセット"
echo "5: 診断のみ"
read -p "選択 (1-5): " choice

case $choice in
    1)
        echo "=== GPU検出問題修復 ==="
        echo "NFD Worker再起動中..."
        kubectl delete pods -n gpu-operator -l app=node-feature-discovery
        echo "✅ NFD Worker再起動完了（5分後に再確認してください）"
        ;;
    2)
        echo "=== DCGM Exporter問題修復 ==="
        echo "DCGM Exporter再起動中..."
        kubectl delete pods -n gpu-operator -l app=nvidia-dcgm-exporter
        echo "✅ DCGM Exporter再起動完了（3分後に再確認してください）"
        ;;
    3)
        echo "=== 監視統合問題修復 ==="
        echo "ServiceMonitor再作成中..."
        kubectl delete servicemonitor -n monitoring nvidia-dcgm-exporter 2>/dev/null
        kubectl apply -f - << 'EOF'
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: nvidia-dcgm-exporter
  namespace: monitoring
  labels:
    app.kubernetes.io/name: kube-prometheus-stack
    app.kubernetes.io/instance: prometheus-cluster
    release: prometheus-cluster
spec:
  jobLabel: job
  selector:
    matchLabels:
      app: nvidia-dcgm-exporter
  namespaceSelector:
    matchNames:
    - gpu-operator
  endpoints:
  - port: metrics
    interval: 15s
    path: /metrics
    scheme: http
    honorLabels: true
    metricRelabelings:
    - sourceLabels: [__name__]
      regex: 'DCGM_.*|up|scrape_.*'
      action: keep
    relabelings:
    - sourceLabels: [__meta_kubernetes_service_name]
      targetLabel: job
      replacement: dcgm-exporter
    - sourceLabels: [__meta_kubernetes_pod_node_name]
      targetLabel: node
    - sourceLabels: [__meta_kubernetes_namespace]
      targetLabel: kubernetes_namespace
EOF
        kubectl patch prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus --type='merge' -p='{"spec":{"serviceMonitorNamespaceSelector":{"matchNames":["monitoring","gpu-operator","kube-system"]}}}' 2>/dev/null
        echo "✅ 監視統合修復完了（3分後に再確認してください）"
        ;;
    4)
        echo "=== 全体リセット ==="
        echo "⚠️ GPU Operatorを再インストールします"
        read -p "続行しますか？ (y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo "GPU Operator削除中..."
            helm uninstall gpu-operator -n gpu-operator >/dev/null 2>&1
            kubectl delete namespace gpu-operator >/dev/null 2>&1
            sleep 30
            echo "GPU Operator再インストール中..."
            kubectl create namespace gpu-operator
            helm install gpu-operator nvidia/gpu-operator --namespace gpu-operator --values gpu-operator-values.yaml --wait --timeout 20m
            echo "✅ 全体リセット完了（10分後に再確認してください）"
        else
            echo "❌ 全体リセットをキャンセルしました"
        fi
        ;;
    5)
        echo "=== 診断のみ実行 ==="
        ./detailed-diagnosis.sh
        ;;
    *)
        echo "無効な選択です"
        ;;
esac

echo ""
echo "修復後の確認方法:"
echo "  ./comprehensive-verification.sh"
