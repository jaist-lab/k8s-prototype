#!/bin/bash
# ArgoCD 総合動作確認

echo "🔍 ArgoCD 総合動作確認"
echo "====================="

# 基本情報収集
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}' 2>/dev/null)

echo "=== ArgoCD Pod状態確認 ==="
kubectl get pods -n argocd

echo ""
echo "=== ArgoCD Service確認 ==="
kubectl get svc -n argocd

echo ""
echo "=== ArgoCD接続テスト ==="
echo "外部アクセス確認..."
if curl -k -s --connect-timeout 5 https://$NODE_IP:32443/healthz >/dev/null; then
    echo "✅ ArgoCD Server外部接続成功"
else
    echo "⚠️ ArgoCD Server外部接続要確認"
fi

echo ""
echo "=== ArgoCD API確認 ==="
API_STATUS=$(curl -k -s https://$NODE_IP:32443/api/version | grep -o '"version"' | wc -l || echo "0")
if [ "$API_STATUS" -gt 0 ]; then
    echo "✅ ArgoCD API応答正常"
else
    echo "⚠️ ArgoCD API応答要確認"
fi

echo ""
echo "=== DNS解決テスト（FQDN対応） ==="
# ArgoCD Pod内からのFQDN解決テスト
ARGOCD_POD=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server --no-headers | head -1 | awk '{print $1}')
if [ -n "$ARGOCD_POD" ]; then
    echo "ArgoCD Pod内FQDN解決テスト:"
    kubectl exec -n argocd $ARGOCD_POD -- nslookup argocd-server.argocd.svc.cluster.local >/dev/null 2>&1 && echo "✅ FQDN解決成功" || echo "⚠️ FQDN解決要確認"
fi

echo ""
echo "=== ArgoCD ログイン確認 ==="
if command -v argocd >/dev/null 2>&1; then
    echo "ArgoCD CLIログインテスト:"
    if argocd login $NODE_IP:32443 --username admin --password jaileon02 --insecure >/dev/null 2>&1; then
        echo "✅ ArgoCD CLIログイン成功"
        argocd version --client
    else
        echo "⚠️ ArgoCD CLIログイン失敗（パスワード要確認）"
    fi
else
    echo "ℹ️ ArgoCD CLI未インストール（WebUI使用推奨）"
fi

echo ""
echo "=== アクセス情報まとめ ==="
echo "ArgoCD Web UI: https://$NODE_IP:32443"
echo "ユーザー名: admin"
echo "パスワード: jaileon02"
echo ""
echo "ℹ️ 初回アクセス時はブラウザでSSL警告が表示される場合があります"
echo "ℹ️ Chrome/Firefox: 「詳細設定」→「安全でないサイトに進む」"

echo ""
echo "=== 成功度評価 ==="
SUCCESS_SCORE=0

# Pod状態確認
RUNNING_PODS=$(kubectl get pods -n argocd --no-headers | grep Running | wc -l)
TOTAL_PODS=$(kubectl get pods -n argocd --no-headers | wc -l)
if [ "$RUNNING_PODS" -eq "$TOTAL_PODS" ] && [ "$TOTAL_PODS" -gt 0 ]; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ Pod状態: 正常"
else
    echo "❌ Pod状態: 要確認 ($RUNNING_PODS/$TOTAL_PODS)"
fi

# Service確認
NODEPORT_SVC=$(kubectl get svc argocd-server -n argocd -o jsonpath='{.spec.type}')
if [ "$NODEPORT_SVC" = "NodePort" ]; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ Service設定: 正常"
else
    echo "❌ Service設定: 要確認"
fi

# API応答確認
if [ "$API_STATUS" -gt 0 ]; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ API応答: 正常"
else
    echo "❌ API応答: 要確認"
fi

# 接続確認
if curl -k -s --connect-timeout 5 https://$NODE_IP:32443/healthz >/dev/null; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ 外部接続: 正常"
else
    echo "❌ 外部接続: 要確認"
fi

echo ""
echo "🎯 ArgoCD インストール成功度: ${SUCCESS_SCORE}%"

if [ $SUCCESS_SCORE -eq 100 ]; then
    echo "🎉 ArgoCD インストール完全成功！"
elif [ $SUCCESS_SCORE -ge 75 ]; then
    echo "✅ ArgoCD インストール成功（一部調整推奨）"
else
    echo "⚠️ ArgoCD インストール要確認（トラブルシューティング推奨）"
fi

echo ""
echo "✅ 総合動作確認完了"
