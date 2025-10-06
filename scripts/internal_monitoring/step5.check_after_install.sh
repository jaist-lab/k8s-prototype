# FQDN対応動作確認スクリプト

echo "🔍 FQDN対応動作確認"
echo "=================="

# Grafana Pod内でのデータソース接続テスト
echo "=== Grafana内部データソース接続確認 ==="
GRAFANA_POD=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=grafana -o name | head -1 | cut -d/ -f2)

if [ -n "$GRAFANA_POD" ]; then
    echo "Grafana Pod: $GRAFANA_POD"
    
    # FQDN解決テスト
    echo ""
    echo "FQDN解決テスト:"
    kubectl exec -n monitoring $GRAFANA_POD -- nslookup prometheus-cluster-kube-pr-prometheus.monitoring.svc.cluster.local
    
    # データソース接続テスト
    echo ""
    echo "データソース接続テスト:"
    kubectl exec -n monitoring $GRAFANA_POD -- curl -s http://prometheus-cluster-kube-pr-prometheus.monitoring.svc.cluster.local:9090/api/v1/targets | grep -o '"health":"[^"]*"' | head -5
    
    # Grafana API経由でのデータソース確認
    echo ""
    echo "Grafana データソース設定確認:"
    sleep 10  # Grafana初期化待ち
    kubectl exec -n monitoring $GRAFANA_POD -- curl -s -u admin:jaileon02 http://localhost:3000/api/datasources | jq '.[] | {name: .name, url: .url, isDefault: .isDefault}' 2>/dev/null || echo "データソース確認要再試行"
fi

echo ""
echo "=== 外部接続確認 ==="
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null)
if curl -s --connect-timeout 5 http://$NODE_IP:32000/login >/dev/null; then
    echo "✅ Grafana外部接続成功: http://$NODE_IP:32000"
else
    echo "❌ Grafana外部接続失敗"
fi

echo ""
echo "✅ FQDN対応動作確認完了"
