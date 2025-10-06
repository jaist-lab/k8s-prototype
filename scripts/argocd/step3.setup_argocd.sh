#!/bin/bash
# ArgoCD 設定適用

echo "🔧 ArgoCD 設定適用"
echo "================="

echo "=== ConfigMap適用 ==="
kubectl apply -f argocd-server-configmap.yaml
kubectl apply -f argocd-rbac-configmap.yaml

echo ""
echo "=== ArgoCD Server再起動 ==="
kubectl rollout restart deployment argocd-server -n argocd

echo ""
echo "=== 再起動完了待ち ==="
kubectl rollout status deployment argocd-server -n argocd

echo ""
echo "✅ 設定適用完了"
