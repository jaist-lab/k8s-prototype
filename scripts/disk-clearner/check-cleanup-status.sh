F'
#!/bin/bash
# 全ノードのクリーンアップ状況確認スクリプト

NODES=(
    "master:172.16.100.14"
    "dlcsv1:172.16.100.31"
    "dlcsv2:172.16.100.32"
    "node101:172.16.100.101"
    "node102:172.16.100.102"
    "node103:172.16.100.103"
    "node104:172.16.100.104"
)

echo "=== Kubernetes Cluster Cleanup Status ==="
echo "Timestamp: $(date)"
echo ""

for node_info in "${NODES[@]}"; do
    node_name="${node_info%%:*}"
    node_ip="${node_info##*:}"
    
    echo "📊 $node_name ($node_ip):"
    echo "----------------------------------------"
    
    # ディスク使用量確認
    echo "💾 Disk Usage:"
    ssh jaist-lab@$node_ip "df -h | grep -E '(/$|ubuntu--lv)'" 2>/dev/null || echo "  ❌ Connection failed"
    
    # 最新クリーンアップログ
    echo ""
    echo "🧹 Last Cleanup:"
    ssh jaist-lab@$node_ip "tail -5 /var/log/k8s-*-cleanup.log 2>/dev/null | head -5" 2>/dev/null || echo "  ❌ No cleanup logs found"
    
    # Cron設定確認
    echo ""
    echo "⏰ Cron Schedule:"
    ssh jaist-lab@$node_ip "crontab -l 2>/dev/null | grep k8s-cleanup" 2>/dev/null || echo "  ❌ No cron job found"
    
    echo ""
    echo "========================================"
    echo ""
done

# クラスタ全体の状況
echo "🌐 Cluster Overview:"
kubectl get nodes -o custom-columns=NAME:.metadata.name,STATUS:.status.conditions[-1].type,DISK:.status.conditions[2].type 2>/dev/null || echo "kubectl unavailable"
