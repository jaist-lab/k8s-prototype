#!/bin/bash
# ArgoCD 基本操作コマンド集

echo "📋 ArgoCD 基本操作コマンド集"
echo "=========================="

NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}' 2>/dev/null)

echo "=== ログイン ==="
echo "argocd login $NODE_IP:32443 --username admin --password jaileon02 --insecure"

echo ""
echo "=== アプリケーション操作 ==="
echo "# アプリケーション作成"
echo "argocd app create <app-name> --repo <git-repo> --path <path> --dest-server https://kubernetes.default.svc.cluster.local --dest-namespace <namespace>"

echo ""
echo "# アプリケーション一覧"
echo "argocd app list"

echo ""
echo "# アプリケーション詳細"
echo "argocd app get <app-name>"

echo ""
echo "# アプリケーション同期"
echo "argocd app sync <app-name>"

echo ""
echo "# アプリケーション削除"
echo "argocd app delete <app-name>"

echo ""
echo "=== クラスター操作 ==="
echo "# クラスター一覧"
echo "argocd cluster list"

echo ""
echo "# クラスター追加"
echo "argocd cluster add <context-name>"

echo ""
echo "=== リポジトリ操作 ==="
echo "# リポジトリ一覧"
echo "argocd repo list"

echo ""
echo "# リポジトリ追加"
echo "argocd repo add <repo-url>"

echo ""
echo "=== その他 ==="
echo "# バージョン確認"
echo "argocd version"

echo ""
echo "# ログアウト"
echo "argocd logout"

echo ""
echo "=== Web UI アクセス ==="
echo "URL: https://$NODE_IP:32443"
echo "ユーザー名: admin"
echo "パスワード: jaileon02"
