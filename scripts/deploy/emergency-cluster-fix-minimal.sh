#!/bin/bash
# 最小限の緊急修復スクリプト（Kubespray設定後用）

set -e

echo "🚨 Minimal Emergency Cluster Repair"
echo "================================="

MASTER_IP="172.16.100.14"
WORKER_IPS="172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104"

# 1. CNI循環依存問題のみ修復（まだ発生する可能性がある）
echo "🔧 Checking and fixing CNI circular dependency..."
for node_ip in $MASTER_IP $WORKER_IPS; do
    ssh jaist-lab@$node_ip "
        if [ -f /etc/cni/net.d/calico-kubeconfig ]; then
            if grep -q 'https://10.233.0.1:443' /etc/cni/net.d/calico-kubeconfig 2>/dev/null; then
                echo 'Fixing CNI config on $node_ip'
                sudo cp /etc/cni/net.d/calico-kubeconfig /etc/cni/net.d/calico-kubeconfig.backup-\$(date +%Y%m%d-%H%M%S)
                sudo sed -i 's|https://10.233.0.1:443|https://$MASTER_IP:6443|g' /etc/cni/net.d/calico-kubeconfig
            else
                echo 'CNI config already correct on $node_ip'
            fi
        else
            echo 'CNI config not found on $node_ip'
        fi
    " || echo "⚠️ Could not check $node_ip"
done

# 2. 状態確認
echo ""
echo "✅ Checking cluster status..."
kubectl get nodes
kubectl get pods --all-namespaces | grep -v Running | grep -v Completed || echo "✅ All pods are running!"

# 3. DNS警告確認
echo ""
echo "🔍 Checking for DNS warnings..."
DNS_WARNINGS=$(kubectl get events -A --field-selector reason=DNSConfigForming --since=5m 2>/dev/null | wc -l)
if [ $DNS_WARNINGS -gt 1 ]; then
    echo "⚠️ $((DNS_WARNINGS-1)) DNS warnings detected - this should be rare with new Kubespray config"
    echo "Consider running the full repair script if issues persist"
else
    echo "✅ No DNS warnings detected"
fi

echo ""
echo "🎉 Minimal repair check completed!"
