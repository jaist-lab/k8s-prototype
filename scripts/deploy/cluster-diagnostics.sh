#!/bin/bash
# クラスター診断スクリプト

echo "🔍 Kubernetes Cluster Diagnostics"
echo "================================"

# ノード状態
echo "📊 Node Status:"
kubectl get nodes -o wide

# Pod状態
echo ""
echo "📊 Critical Pod Status:"
kubectl get pods -n kube-system -o wide

# DNS警告チェック
echo ""
echo "🔍 DNS Warning Check:"
DNS_WARNINGS=$(kubectl get events -A --field-selector reason=DNSConfigForming --since=1h 2>/dev/null | wc -l)
if [ $DNS_WARNINGS -gt 1 ]; then
    echo "⚠️ $((DNS_WARNINGS-1)) DNS warnings in last hour:"
    kubectl get events -A --field-selector reason=DNSConfigForming --since=1h
else
    echo "✅ No DNS warnings in last hour"
fi

# DNS解決テスト
echo ""
echo "🌐 DNS Resolution Test:"
if kubectl run dns-test-$(date +%s) --image=busybox --rm -i --restart=Never --timeout=30s -- nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then
    echo "✅ DNS resolution working"
else
    echo "❌ DNS resolution failed"
fi

# CoreDNS設定確認
echo ""
echo "🔍 CoreDNS Configuration:"
kubectl get configmap coredns -n kube-system -o jsonpath='{.data.Corefile}' | grep -A 5 forward

echo ""
echo "🎯 Diagnostics completed"
