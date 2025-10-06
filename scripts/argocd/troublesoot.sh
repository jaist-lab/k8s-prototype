#!/bin/bash
# ArgoCD 緊急時対応

echo "🚨 ArgoCD 緊急時対応"
echo "=================="

echo "問題の種類を選択してください:"
echo "1: ArgoCD Pod起動失敗"
echo "2: Web UI接続失敗"
echo "3: パスワード問題"
echo "4: 全体リセット"
echo "5: ログ確認"
read -p "選択 (1-5): " choice

case $choice in
    1)
        echo "=== ArgoCD Pod再起動 ==="
        kubectl rollout restart deployment -n argocd
        kubectl rollout status deployment/argocd-server -n argocd
        echo "✅ Pod再起動完了"
        ;;
    2)
        echo "=== NodePort設定確認・修復 ==="
        kubectl patch svc argocd-server -n argocd -p '{"spec":{"type":"NodePort","ports":[{"name":"https","port":443,"protocol":"TCP","targetPort":8080,"nodePort":32443}]}}'
        kubectl get svc argocd-server -n argocd
        echo "✅ NodePort設定修復完了"
        ;;
    3)
        echo "=== パスワードリセット ==="
        # 初期シークレット再作成
        DEFAULT_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)
        if [ -z "$DEFAULT_PASSWORD" ]; then
            # 初期シークレットが削除されている場合
            kubectl -n argocd create secret generic argocd-initial-admin-secret --from-literal=password=$(openssl rand -base64 16)
            DEFAULT_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)
        fi
        echo "一時パスワード: $DEFAULT_PASSWORD"
        echo "このパスワードでログイン後、jaileon02に変更してください"
        ;;
    4)
        echo "=== ArgoCD 全体リセット ==="
        read -p "ArgoCD を再インストールしますか？ (y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            kubectl delete namespace argocd
            sleep 30
            kubectl create namespace argocd
            kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
            echo "✅ ArgoCD リセット完了（初期設定が必要です）"
        fi
        ;;
    5)
        echo "=== ログ確認 ==="
        echo "ArgoCD Server ログ:"
        kubectl logs -n argocd deployment/argocd-server --tail=20
        echo ""
        echo "ArgoCD Application Controller ログ:"
        kubectl logs -n argocd deployment/argocd-application-controller --tail=20
        ;;
    *)
        echo "無効な選択です"
        ;;
esac
