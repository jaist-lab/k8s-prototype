#!/bin/bash
# 緊急時クラスター修復スクリプト（DNS問題対応版）

set -e

echo "🚨 Emergency Cluster Repair Starting (with DNS fix)..."
echo "=================================================="

MASTER_IP="172.16.100.14"
WORKER_IPS="172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104"

# 1. systemd-resolved設定修復（DNS警告対策）
echo "🔧 Step 1: Fixing systemd-resolved configuration..."
for node_ip in $MASTER_IP $WORKER_IPS; do
  echo "  - Configuring systemd-resolved on $node_ip"
  ssh jaist-lab@$node_ip "
    sudo cp /etc/systemd/resolved.conf /etc/systemd/resolved.conf.backup-\$(date +%Y%m%d-%H%M%S) 2>/dev/null || true
    sudo tee /etc/systemd/resolved.conf > /dev/null << EOL
[Resolve]
DNS=150.65.0.1 8.8.8.8
FallbackDNS=8.8.4.4
Domains=~.
DNSSEC=no
DNSStubListener=yes
EOL
    sudo systemctl restart systemd-resolved
  "
done

echo "⏳ Waiting for systemd-resolved to stabilize..."
sleep 30

# 2. Calico kubeconfig修復（CNI循環依存対策）
echo "🔧 Step 2: Fixing Calico kubeconfig on all nodes..."
for node_ip in $MASTER_IP $WORKER_IPS; do
  echo "  - Fixing CNI config on $node_ip"
  ssh jaist-lab@$node_ip "
    sudo cp /etc/cni/net.d/calico-kubeconfig /etc/cni/net.d/calico-kubeconfig.backup 2>/dev/null || true
    sudo sed -i 's|https://10.233.0.1:443|https://$MASTER_IP:6443|g' /etc/cni/net.d/calico-kubeconfig 2>/dev/null || true
  "
done

# 3. CoreDNS設定修復（resolv.conf参照除去）
echo "🔧 Step 3: Fixing CoreDNS configuration..."
kubectl patch configmap coredns -n kube-system --patch '
data:
  Corefile: |
    .:53 {
        errors
        health {
            lameduck 5s
        }
        ready
        kubernetes cluster.local in-addr.arpa ip6.arpa {
          pods insecure
          fallthrough in-addr.arpa ip6.arpa
        }
        prometheus :9153
        forward . 150.65.0.1 8.8.8.8 8.8.4.4 {
          prefer_udp
          max_concurrent 1000
        }
        cache 30
        loop
        reload
        loadbalance
    }'

# 4. calico-kube-controllers無効化（循環依存回避）
echo "🔧 Step 4: Disabling calico-kube-controllers..."
kubectl scale deployment -n kube-system calico-kube-controllers --replicas=0 2>/dev/null || true

# 5. マスターノード修復
echo "🔧 Step 5: Restarting services on master node..."
ssh jaist-lab@$MASTER_IP "sudo systemctl restart containerd && sleep 10 && sudo systemctl restart kubelet"
sleep 30

# 6. ワーカーノード修復
echo "🔧 Step 6: Restarting services on worker nodes..."
for node_ip in $WORKER_IPS; do
  echo "  - Restarting services on $node_ip"
  ssh jaist-lab@$node_ip "sudo systemctl restart containerd && sleep 5 && sudo systemctl restart kubelet"
done

# 7. CoreDNS再起動
echo "🔧 Step 7: Restarting CoreDNS..."
kubectl rollout restart deployment coredns -n kube-system

sleep 60

# 8. 状態確認
echo "✅ Step 8: Checking cluster status..."
echo ""
echo "📊 Node Status:"
kubectl get nodes

echo ""
echo "📊 Pod Status:"
kubectl get pods --all-namespaces | grep -v Running | grep -v Completed || echo "✅ All pods are running!"

echo ""
echo "📊 DNS Warning Check:"
DNS_WARNINGS=$(kubectl get events -A --field-selector reason=DNSConfigForming --since=5m 2>/dev/null | wc -l)
if [ $DNS_WARNINGS -gt 1 ]; then
  echo "⚠️  DNS warnings still present - may need additional time to resolve"
else
  echo "✅ No recent DNS warnings detected"
fi

echo ""
echo "🎉 Emergency cluster repair completed!"
echo "📝 Monitor DNS warnings over the next 10 minutes to confirm resolution"
