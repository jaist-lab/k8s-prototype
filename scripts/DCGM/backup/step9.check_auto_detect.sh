#!/bin/bash
# インストール確認スクリプト（完全自動検出版）

echo "📊 GPU Operator状況確認（完全自動検出版）"
echo "========================================"

# DaemonSet状況
echo "=== DaemonSet自動検出状況 ==="
kubectl get daemonsets -n gpu-operator

echo ""
echo "=== Pod自動配置状況 ==="
kubectl get pods -n gpu-operator -o wide

echo ""
echo "=== GPUリソース自動認識確認 ==="
kubectl get nodes -o custom-columns="NAME:.metadata.name,GPU_COUNT:.status.allocatable.nvidia\.com/gpu" | grep -v '<none>'

echo ""
echo "=== 自動検出ラベル確認 ==="
echo "NFDによる自動ラベル:"
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}: {.metadata.labels.feature\.node\.kubernetes\.io/pci-10de\.present}{"\n"}{end}' | grep -v ': $'

echo ""
echo "GPU Operatorによる自動ラベル:"
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}: GPU={.metadata.labels.nvidia\.com/gpu\.count} Product={.metadata.labels.nvidia\.com/gpu\.product}{"\n"}{end}' | grep -v ': GPU= Product=$'

echo ""
echo "=== NVIDIAドライバー動作確認 ==="
# Device PluginのPodでnvidia-smiを実行
DEVICE_PLUGIN_POD=$(kubectl get pods -n gpu-operator -l app=nvidia-device-plugin-daemonset --no-headers | head -1 | awk '{print $1}')

if [ -n "$DEVICE_PLUGIN_POD" ]; then
    echo "Device Plugin Pod: $DEVICE_PLUGIN_POD"
    kubectl exec -n gpu-operator $DEVICE_PLUGIN_POD -- nvidia-smi --query-gpu=name,driver_version --format=csv,noheader
else
    echo "Device Plugin Podが見つかりません"
fi

echo ""
echo "=== 🔧 NEW: 監視統合状況確認 ==="
PROMETHEUS_EXISTS=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers 2>/dev/null | wc -l)
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    echo "✅ Prometheus監視システム検出"
    
    # ServiceMonitor確認
    SERVICEMONITOR_EXISTS=$(kubectl get servicemonitor -n monitoring nvidia-dcgm-exporter 2>/dev/null | wc -l)
    if [ $SERVICEMONITOR_EXISTS -gt 0 ]; then
        echo "  ✅ DCGM ServiceMonitor作成済み"
        
        # Target状況確認
        sleep 10
        PROMETHEUS_POD=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus -o name | head -1 | cut -d/ -f2)
        if [ -n "$PROMETHEUS_POD" ]; then
            DCGM_TARGET=$(kubectl exec -n monitoring $PROMETHEUS_POD -c prometheus -- wget -qO- 'http://localhost:9090/api/v1/targets' 2>/dev/null | grep -c "dcgm-exporter" || echo "0")
            echo "  �� Prometheus Target数: $DCGM_TARGET"
        fi
    else
        echo "  ⚠️ DCGM ServiceMonitor未作成"
    fi
    
    NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}' 2>/dev/null)
    echo "  📊 Prometheus UI: http://$NODE_IP:32090/targets"
else
    echo "ℹ️ Prometheus監視システム未検出"
fi
