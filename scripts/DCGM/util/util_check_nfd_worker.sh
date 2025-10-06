#!/bin/bash
# GPU自動検出問題の個別診断

echo "🔍 GPU自動検出問題診断"
echo "===================="

echo "=== NFD Worker状況 ==="
kubectl get pods -n gpu-operator -l app=node-feature-discovery

echo ""
echo "=== PCI デバイス直接確認 ==="
for node_ip in 172.16.100.31 172.16.100.32; do
    node_name=$(ssh jaist-lab@$node_ip "hostname" 2>/dev/null)
    pci_count=$(ssh jaist-lab@$node_ip "lspci | grep -i nvidia | wc -l" 2>/dev/null)
    echo "$node_name ($node_ip): $pci_count NVIDIA PCIデバイス"
done

echo ""
echo "=== 解決策 ==="
echo "1. NFD Worker再起動: kubectl delete pods -n gpu-operator -l app=node-feature-discovery"
echo "2. 10分待機後に再確認"
