#!/bin/bash
# GPU環境緊急時対応スクリプト

echo "🚨 GPU環境緊急時対応"
echo "=================="

echo "=== Step 1: NFD Worker Pod再起動（自動検出修復） ==="
kubectl delete pods -n gpu-operator -l app=node-feature-discovery

echo ""
echo "=== Step 2: GPU関連Pod全体再起動 ==="
kubectl delete pods -n gpu-operator --field-selector=status.phase!=Running

echo ""
echo "=== Step 3: 完全自動検出状況再確認 ==="
kubectl get nodes -l feature.node.kubernetes.io/pci-10de.present=true

echo ""
echo "=== Step 4: GPU Operator再起動 ==="
kubectl rollout restart deployment gpu-operator -n gpu-operator

echo ""
echo "=== 🔧 NEW: Step 5: 監視統合修復 ==="
PROMETHEUS_EXISTS=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers 2>/dev/null | wc -l)
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    echo "監視統合修復中..."
    
    # ServiceMonitor再作成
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
    
    # Prometheus設定確認・更新
    kubectl patch prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus --type='merge' -p='{
        "spec": {
            "serviceMonitorNamespaceSelector": {
                "matchNames": ["monitoring", "gpu-operator", "kube-system"]
            }
        }
    }' 2>/dev/null || echo "Prometheus設定更新スキップ"
    
    echo "✅ 監視統合修復完了"
else
    echo "ℹ️ 監視システム未検出 - GPU Operator単体修復"
fi

echo ""
echo "=== Step 6: 修復結果確認 ==="
sleep 60
kubectl get pods -n gpu-operator
kubectl get nodes -o custom-columns="NAME:.metadata.name,GPU:.status.allocatable.nvidia\.com/gpu"

echo ""
echo "✅ 緊急時対応完了"
