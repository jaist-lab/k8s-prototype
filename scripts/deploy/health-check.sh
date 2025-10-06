#!/bin/bash
# 包括的クラスターヘルスチェックスクリプト

echo "🏥 Comprehensive Kubernetes Cluster Health Check"
echo "=============================================="
echo "Timestamp: $(date)"

EXIT_CODE=0

# ノード状態確認
echo ""
echo "📊 Node Status Check:"
NOT_READY=$(kubectl get nodes | grep -v Ready | grep -v NAME | wc -l)
if [ $NOT_READY -gt 0 ]; then
  echo "❌ $NOT_READY nodes are not ready"
  kubectl get nodes
  EXIT_CODE=1
else
  echo "✅ All nodes are ready ($(kubectl get nodes --no-headers | wc -l) nodes)"
fi

# Pod状態確認
echo ""
echo "🔍 Pod Status Check:"
FAILED_PODS=$(kubectl get pods --all-namespaces | grep -E "(Error|CrashLoopBackOff|Pending)" | wc -l)
if [ $FAILED_PODS -gt 0 ]; then
  echo "❌ $FAILED_PODS pods have issues"
  kubectl get pods --all-namespaces | grep -E "(Error|CrashLoopBackOff|Pending)"
  EXIT_CODE=1
else
  echo "✅ All pods are running normally"
fi

# DNS テスト（FQDN使用）
echo ""
echo "🌐 DNS Resolution Test:"
if kubectl run dns-test-$(date +%s) --image=busybox --rm -i --restart=Never --timeout=30s -- nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then
  echo "✅ DNS resolution working (FQDN)"
else
  echo "❌ DNS resolution failed"
  EXIT_CODE=1
fi

# CoreDNS状態確認
echo ""
echo "🔍 CoreDNS Status Check:"
COREDNS_READY=$(kubectl get pods -n kube-system -l k8s-app=kube-dns --no-headers | grep "1/1" | wc -l)
if [ $COREDNS_READY -eq 2 ]; then
  echo "✅ CoreDNS is running (2/2 pods ready)"
else
  echo "⚠️ CoreDNS issues detected"
  kubectl get pods -n kube-system -l k8s-app=kube-dns
  EXIT_CODE=1
fi

# DNS警告確認
echo ""
echo "🔍 DNS Warning Check:"
DNS_WARNINGS=$(kubectl get events -A --field-selector reason=DNSConfigForming --since=10m 2>/dev/null | wc -l)
if [ $DNS_WARNINGS -gt 1 ]; then
  echo "⚠️ $((DNS_WARNINGS-1)) DNSConfigForming warnings detected in last 10 minutes"
  echo "💡 Run ./scripts/dns-config-fix.sh if warnings persist"
  EXIT_CODE=1
else
  echo "✅ No recent DNSConfigForming warnings"
fi

# システムリソース確認
echo ""
echo "📊 System Resource Check:"
echo "Node resource usage:"
kubectl top nodes 2>/dev/null || echo "⚠️ Metrics server not available"

# 重要なサービス確認
echo ""
echo "⚙️ Critical Services Status:"
echo "  - API Server: $(kubectl cluster-info | grep 'control plane' | grep -o 'https://[^[:space:]]*')"
echo "  - CoreDNS Service: $(kubectl get svc -n kube-system coredns -o jsonpath='{.spec.clusterIP}')"
echo "  - Ingress Controllers: $(kubectl get pods -n ingress-nginx --no-headers 2>/dev/null | grep Running | wc -l) running"
echo "  - Cert Manager: $(kubectl get pods -n cert-manager --no-headers 2>/dev/null | grep Running | wc -l) running"

# 最近のイベント確認
echo ""
echo "📋 Recent Events (errors/warnings only):"
kubectl get events --all-namespaces --field-selector type!=Normal --since=1h 2>/dev/null | tail -5 || echo "No recent warning/error events"

echo ""
if [ $EXIT_CODE -eq 0 ]; then
  echo "🎉 Comprehensive health check completed successfully!"
  echo "💡 Note: For DNS resolution, always use FQDN format (e.g., service.namespace.svc.cluster.local)"
else
  echo "⚠️ Health check detected issues - see details above"
  echo "🔧 Consider running emergency repair scripts:"
  echo "   - For general issues: ./scripts/emergency-cluster-fix.sh"
  echo "   - For DNS issues only: ./scripts/dns-config-fix.sh"
fi

exit $EXIT_CODE
