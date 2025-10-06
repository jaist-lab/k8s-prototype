#!/bin/bash
# ArgoCD 詳細診断

echo "🔍 ArgoCD 詳細診断"
echo "=================="

echo "=== ネームスペース状態 ==="
kubectl get all -n argocd

echo ""
echo "=== ConfigMap確認 ==="
kubectl get configmaps -n argocd

echo ""
echo "=== Secret確認 ==="
kubectl get secrets -n argocd

echo ""
echo "=== Service詳細 ==="
kubectl describe svc argocd-server -n argocd

echo ""
echo "=== Deployment状態 ==="
kubectl describe deployment argocd-server -n argocd | grep -A 10 "Conditions:"

echo ""
echo "=== Pod詳細 ==="
kubectl get pods -n argocd -o wide

echo ""
echo "=== イベント確認 ==="
kubectl get events -n argocd --sort-by='.lastTimestamp' | tail -10

echo ""
echo "=== リソース使用量 ==="
kubectl top pods -n argocd 2>/dev/null || echo "Metrics server未利用"

echo ""
echo "=== ネットワーク確認 ==="
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}')
echo "External access test: https://$NODE_IP:32443"
curl -k -s --connect-timeout 5 https://$NODE_IP:32443/healthz && echo "✅ 接続成功" || echo "❌ 接続失敗"

echo ""
echo "=== FQDN解決確認 ==="
kubectl run dns-test --image=busybox --rm -i --restart=Never --timeout=30s -- nslookup argocd-server.argocd.svc.cluster.local && echo "✅ FQDN解決成功" || echo "❌ FQDN解決失敗"

echo ""
echo "✅ 詳細診断完了"
