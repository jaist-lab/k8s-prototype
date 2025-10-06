#!/bin/bash
# Prometheus/Grafanaインストールスクリプト

echo "🚀 監視システムインストール"
echo "==================================="

# 既存削除
echo "=== 既存リリース削除 ==="

helm uninstall prometheus-cluster -n monitoring
kubectl delete configmap -n monitoring prometheus-cluster-grafana
# Pod完全終了待ち

echo "Pod終了待ち..."
sleep 30

# 設定ファイル確認
echo ""
echo "=== 設定ファイル確認 ==="
if [ ! -f "prometheus-cluster-values.yaml" ]; then
    echo "❌ prometheus-cluster-values.yaml が見つかりません"
    exit 1
fi
echo "✅ 設定ファイル確認完了"

echo "=== ファイアウォール設定 ==="
for node in node101 node102 node103 node104 node105 dlcsv1 dlcsv2; do
  echo "Setting up firewall on $node"
  ssh $node "sudo ufw allow 9100/tcp"
done
echo "✅ Exporterポート9100のファイアウォール設定完了"


echo "1. ネームスペース作成"
kubectl apply -f monitoring-namespace.yaml

echo "2. Prometheus Operator インストール（Helm）"
#kubectl delete configmap -n monitoring prometheus-cluster-grafana
helm install prometheus-cluster prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values prometheus-cluster-values.yaml \
  --wait \
  --timeout 20m


INSTALL_RESULT=$?

if [ $INSTALL_RESULT -eq 0 ]; then
    echo ""
    echo "✅ Prometheus インストール完了"
    
    # Pod起動待ち
    echo "=== Pod起動待ち（30秒） ==="
    sleep 30
    
    # DCGM ServiceMonitor適用
    echo ""
    echo "=== DCGM ServiceMonitor FQDN対応版適用 ==="
    echo "3. GPU監視ルール適用"
    kubectl apply -f gpu-monitoring-rules.yaml

    echo "4. ServiceMonitor適用"
    kubectl apply -f dcgm-servicemonitor.yaml
    kubectl apply -f node-exporter-servicemonitor.yaml

    echo "5. 追加設定適用（必要に応じて）"
    kubectl apply -f prometheus-additional-config.yaml
    kubectl apply -f alertmanager-config.yaml
    echo "✅ 全YAML適用完了"

    echo ""
    echo "=== インストール状況確認 ==="
    kubectl get pods -n monitoring
    
    echo ""
    echo "=== サービス確認（FQDN確認用） ==="
    kubectl get svc -n monitoring -o wide

    echo ""
    echo "=== GPU環境保護確認 ==="
    GPU_PODS=$(kubectl get pods -n monitoring -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
    if [ $GPU_PODS -eq 0 ]; then
        echo "✅ GPU環境保護成功"
    else
        echo "⚠️ $GPU_PODS 個のPodがGPUノードに配置されています"
    fi
    
    echo ""
    echo "=== マスターノード配置確認 ==="
    MASTER_PODS=$(kubectl get pods -n monitoring -o wide | grep master | wc -l)
    echo "マスターノード配置Pod数: $MASTER_PODS"

    # DNSはnodeloalDNSを無効にしているためエラーとなる。
    # ただしHTTP通信は可能なため、FQDN解決テストは行わない。
    #
    # echo ""
    # echo "=== DNS解決テスト ==="
    # PROMETHEUS_POD=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus -o name | head -1 | cut -d/ -f2)
    # if [ -n "$PROMETHEUS_POD" ]; then
    #     echo "Prometheus Pod内からのFQDN解決テスト:"
    #     kubectl exec -n monitoring $PROMETHEUS_POD -c prometheus -- nslookup prometheus-cluster-kube-pr-prometheus.monitoring.svc.cluster.local || echo "DNS解決テスト要再試行"
    # fi
    
    echo ""
    echo "=== アクセス情報 ==="
    NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null)
    echo "Prometheus: http://$NODE_IP:32090/targets"
    echo "Grafana: http://$NODE_IP:32000"
    echo "  ユーザー: admin"
    echo "  パスワード: jaileon02"
    
else
    echo ""
    echo "❌ インストール失敗"
    kubectl get events -n monitoring --sort-by='.lastTimestamp' | tail -10
    exit 1
fi
echo ""

echo "✅ 設定適用完了"
