#!/bin/bash
# DNS Configuration Fix - Remove 8.8.8.8 completely

set -e

echo "Fixing DNSConfigForming warning by removing 8.8.8.8..."

# systemd-resolved設定（8.8.8.8を完全削除）
for node_ip in 172.16.100.14 172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104; do
  echo "Updating $node_ip..."
  ssh jaist-lab@$node_ip "
sudo tee /etc/systemd/resolved.conf > /dev/null << 'EOL'
[Resolve]
DNS=150.65.0.1
FallbackDNS=
Domains=~.
DNSSEC=no
DNSStubListener=yes
Cache=yes
ReadEtcHosts=yes
EOL
sudo systemctl restart systemd-resolved"
done

# CoreDNS設定（8.8.8.8を削除）
kubectl patch configmap coredns -n kube-system --patch '
data:
  Corefile: |
    .:53 {
        errors
        health { lameduck 5s }
        ready
        kubernetes cluster.local in-addr.arpa ip6.arpa {
          pods insecure
          fallthrough in-addr.arpa ip6.arpa
        }
        prometheus :9153
        forward . 150.65.0.1 {
          max_concurrent 1000
        }
        cache 30
        loop
        reload
        loadbalance
    }'

kubectl rollout restart deployment coredns -n kube-system