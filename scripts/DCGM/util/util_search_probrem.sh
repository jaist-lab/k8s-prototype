#!/bin/bash
# 詳細診断スクリプト（修正版）

echo "🔍 GPU環境詳細診断"
echo "=================="

echo "=== 1. ハードウェアレベル診断 ==="
for node_ip in 172.16.100.31 172.16.100.32; do
    node_name=$(ssh jaist-lab@$node_ip "hostname" 2>/dev/null || echo "接続失敗")
    echo "--- $node_name ($node_ip) ---"
    
    if [ "$node_name" != "接続失敗" ]; then
        # PCI デバイス確認
        pci_devices=$(ssh jaist-lab@$node_ip "lspci | grep -i nvidia | wc -l" 2>/dev/null || echo "0")
        echo "PCI NVIDIA デバイス数: $pci_devices"
        
        # ドライバー確認
        driver_status=$(ssh jaist-lab@$node_ip "nvidia-smi -L 2>/dev/null | wc -l || echo '0'")
        echo "ドライバー認識GPU数: $driver_status"
        
        # カーネルモジュール確認
        nvidia_module=$(ssh jaist-lab@$node_ip "lsmod | grep nvidia | wc -l" 2>/dev/null || echo "0")
        echo "NVIDIAカーネルモジュール数: $nvidia_module"
    else
        echo "SSH接続失敗 - ネットワーク確認が必要"
    fi
    echo ""
done

echo "=== 2. Kubernetesレベル診断 ==="
echo "NFD検出状況:"
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}: PCI-NVIDIA={.metadata.labels.feature\.node\.kubernetes\.io/pci-10de\.present}{"\n"}{end}' | sed 's/: PCI-NVIDIA=$/: PCI-NVIDIA=<none>/'

echo ""
echo "GPU Operator検出状況:"
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}: GPU-Present={.metadata.labels.nvidia\.com/gpu\.present} GPU-Count={.metadata.labels.nvidia\.com/gpu\.count}{"\n"}{end}' | sed 's/GPU-Present= GPU-Count=$/GPU-Present=<none> GPU-Count=<none>/'

echo ""
echo "=== 3. Pod レベル診断 ==="
echo "GPU Operator Pod状況:"
kubectl get pods -n gpu-operator -o wide --no-headers | awk '{print $1 " -> " $3 " (" $7 ")"}'

echo ""
echo "Device Plugin 詳細:"
DEVICE_PLUGIN_POD=$(kubectl get pods -n gpu-operator -l app=nvidia-device-plugin-daemonset --no-headers | head -1 | awk '{print $1}')
if [ -n "$DEVICE_PLUGIN_POD" ]; then
    echo "Device Plugin Pod: $DEVICE_PLUGIN_POD"
    echo "最新ログ (5行):"
    kubectl logs -n gpu-operator $DEVICE_PLUGIN_POD --tail=5 2>/dev/null || echo "ログ取得失敗"
else
    echo "Device Plugin Pod未発見"
fi

echo ""
echo "=== 4. DCGM Exporter 詳細診断 ==="
DCGM_PODS=$(kubectl get pods -n gpu-operator -l app=nvidia-dcgm-exporter --no-headers)
echo "DCGM Exporter Pod数: $(echo "$DCGM_PODS" | wc -l)"

if [ -n "$DCGM_PODS" ]; then
    echo "$DCGM_PODS" | while read pod status ready restarts age; do
        echo "Pod: $pod -> $status"
        if [ "$status" = "Running" ]; then
            echo "  メトリクス確認:"
            METRIC_TEST=$(kubectl exec -n gpu-operator $pod -- wget -qO- localhost:9400/metrics 2>/dev/null | grep "DCGM_FI_DEV_GPU_UTIL" | wc -l || echo "0")
            echo "  GPU使用率メトリクス数: $METRIC_TEST"
            
            if [ "$METRIC_TEST" -eq 0 ]; then
                echo "  📝 トラブルシューティング:"
                echo "    - Pod再起動: kubectl delete pod -n gpu-operator $pod"
                echo "    - ログ確認: kubectl logs -n gpu-operator $pod"
            fi
        fi
    done
else
    echo "DCGM Exporter Pod未発見"
    echo "📝 可能な原因:"
    echo "  - GPU Operator未インストール"
    echo "  - DaemonSetが正常に動作していない"
    echo "  - GPUノードが認識されていない"
fi

echo ""
echo "=== 5. 監視統合診断 ==="
PROMETHEUS_EXISTS=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers 2>/dev/null | wc -l)
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    echo "✅ Prometheus監視システム検出"
    
    echo ""
    echo "ServiceMonitor診断:"
    if kubectl get servicemonitor -n monitoring nvidia-dcgm-exporter >/dev/null 2>&1; then
        echo "✅ ServiceMonitor存在"
        kubectl describe servicemonitor -n monitoring nvidia-dcgm-exporter | grep -A 10 "Labels:"
    else
        echo "❌ ServiceMonitor未作成"
        echo "📝 作成方法: kubectl apply -f dcgm-servicemonitor.yaml"
    fi
    
    echo ""
    echo "Prometheus設定診断:"
    NAMESPACE_SELECTOR=$(kubectl get prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus -o jsonpath='{.spec.serviceMonitorNamespaceSelector}' 2>/dev/null)
    if [ -n "$NAMESPACE_SELECTOR" ] && [ "$NAMESPACE_SELECTOR" != "null" ]; then
        echo "✅ NamespaceSelector設定済み: $NAMESPACE_SELECTOR"
    else
        echo "❌ NamespaceSelector未設定"
        echo "📝 設定方法: kubectl patch prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus --type='merge' -p='{\"spec\":{\"serviceMonitorNamespaceSelector\":{\"matchNames\":[\"monitoring\",\"gpu-operator\"]}}}'"
    fi
else
    echo "ℹ️ Prometheus監視システム未検出"
fi

echo ""
echo "=== 6. ネットワーク診断 ==="
echo "DCGM Exporter接続テスト:"
for node_ip in 172.16.100.31 172.16.100.32; do
    if timeout 5 bash -c "echo >/dev/tcp/$node_ip/9400" 2>/dev/null; then
        echo "  $node_ip:9400 ✅ ポート接続成功"
        # HTTPリクエストテスト
        if timeout 5 wget -qO- http://$node_ip:9400/metrics >/dev/null 2>&1; then
            echo "  $node_ip:9400 ✅ HTTP応答成功"
        else
            echo "  $node_ip:9400 ⚠️ HTTP応答失敗"
        fi
    else
        echo "  $node_ip:9400 ❌ ポート接続失敗"
    fi
done

echo ""
echo "=== 7. 推奨対処法 ==="
echo "1. ハードウェア問題: ノード再起動・ドライバー再インストール"
echo "2. NFD問題: kubectl delete pods -n gpu-operator -l app=node-feature-discovery"
echo "3. GPU Operator問題: helm upgrade gpu-operator nvidia/gpu-operator --namespace gpu-operator --values gpu-operator-values.yaml"
echo "4. DCGM問題: kubectl delete pods -n gpu-operator -l app=nvidia-dcgm-exporter"
echo "5. 監視統合問題: ServiceMonitor再作成・Prometheus設定更新"
echo "6. ネットワーク問題: ファイアウォール確認・Service確認"

echo ""
echo "✅ 詳細診断完了"
