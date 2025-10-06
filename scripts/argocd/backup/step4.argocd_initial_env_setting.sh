#!/bin/bash
# ArgoCD初期設定スクリプト

echo "⚙️ ArgoCD初期設定"
echo "=================="

# ArgoCD CLI インストール（必要に応じて）
echo "=== ArgoCD CLI確認・インストール ==="
if ! command -v argocd >/dev/null 2>&1; then
    echo "ArgoCD CLIをインストール中..."
    curl -sSL -o argocd-linux-amd64 https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
    sudo install -m 555 argocd-linux-amd64 /usr/local/bin/argocd
    rm argocd-linux-amd64
    echo "✅ ArgoCD CLI インストール完了"
else
    echo "✅ ArgoCD CLI インストール済み"
fi

# アクセス情報取得
echo ""
echo "=== アクセス情報取得 ==="
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null)
ARGOCD_URL="https://$NODE_IP:32443"
PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d && echo  "") 


echo "ArgoCD URL: $ARGOCD_URL"
echo "ユーザー: admin"
echo "パスワード: $PASSWORD"

# ArgoCD CLI ログイン確認
echo ""
echo "=== ArgoCD CLI ログインテスト ==="
# 自己署名証明書を許可してログイン
if argocd login $NODE_IP:32443 --username admin --password $PASSWORD --insecure 2>/dev/null; then
    echo "✅ ArgoCD CLI ログイン成功"
    
    # 基本情報確認
    echo ""
    echo "=== ArgoCD情報確認 ==="
    argocd version --client
    argocd account list
    
else
    echo "⚠️ ArgoCD CLI ログイン失敗（UIアクセスは可能）"
fi

echo ""
echo "✅ ArgoCD初期設定完了"
