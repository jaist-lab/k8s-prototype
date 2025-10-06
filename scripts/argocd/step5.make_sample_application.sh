#!/bin/bash
# ArgoCD サンプルアプリケーション作成

echo "�� ArgoCD サンプルアプリケーション作成"
echo "==================================="

# ArgoCD CLIを使用してサンプルアプリケーション作成
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}' 2>/dev/null)

echo "=== ArgoCD ログイン ==="
argocd login $NODE_IP:32443 --username admin --password jaileon02 --insecure

echo ""
echo "=== サンプルアプリケーション作成 ==="
argocd app create guestbook \
  --repo https://github.com/argoproj/argocd-example-apps.git \
  --path guestbook \
  --dest-server https://kubernetes.default.svc.cluster.local \
  --dest-namespace default

echo ""
echo "=== アプリケーション同期 ==="
argocd app sync guestbook

echo ""
echo "=== アプリケーション状態確認 ==="
argocd app get guestbook

echo ""
echo "✅ サンプルアプリケーション作成完了"
echo "Web UIで確認: https://$NODE_IP:32443"
