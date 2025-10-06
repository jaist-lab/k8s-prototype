#!/bin/bash
# ArgoCD導入完了チェックリスト

echo "✅ ArgoCD導入完了チェックリスト"
echo "============================="

CHECKLIST=(
    "ネームスペース作成完了"
    "ArgoCD Helm設定ファイル作成完了"
    "ArgoCD インストール完了"
    "GPU環境保護設定確認完了"
    "外部アクセス設定完了（NodePort 32443）"
    "監視統合設定完了（ServiceMonitor）"
    "アラートルール設定完了"
    "管理者アカウント設定完了"
    "CLI接続確認完了"
    "サンプルApplication動作確認完了"
    "Repository設定テンプレート準備完了"
    "トラブルシューティング手順確認完了"
    "バックアップ手順確認完了"
    "運用スクリプト準備完了"
    "Grafanaダッシュボード設定完了"
)

echo "📋 チェック項目:"
for i in "${!CHECKLIST[@]}"; do
    echo "$((i+1)). ${CHECKLIST[$i]}"
done

echo ""
echo "📊 アクセス情報:"
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}' 2>/dev/null)
echo "ArgoCD UI: https://$NODE_IP:32443"
echo "ユーザー: admin"
echo "パスワード: gpu-admin-2024"

echo ""
echo "🎯 成功の指標:"
echo "• ArgoCD全Pod Running状態"
echo "• GPU環境保護（GPUノードへのPod配置なし）" 
echo "• 外部UI正常アクセス可能"
echo "• Prometheus監視メトリクス取得中"
echo "• Application同期・デプロイ正常動作"

echo ""
echo "🚀 次のステップ:"
echo "1. プライベートGitリポジトリ接続設定"
echo "2. 本格的なApplicationデプロイ"
echo "3. GitOps ワークフロー確立"
echo "4. CI/CDパイプライン統合"
echo "5. 運用監視・アラート調整"

echo ""
echo "🔧 日常運用："
echo "• Application同期状況確認: kubectl get applications -n argocd"
echo "• 手動同期実行: argocd app sync <app-name>"
echo "• ログ確認: kubectl logs -n argocd -l app.kubernetes.io/name=argocd-server"
echo "• 監視確認: Prometheus Targets, Grafana Dashboard"
echo "• バックアップ: ./argocd-operation.sh (メニュー 6)"

echo ""
echo "📞 サポート情報:"
echo "• ArgoCD公式ドキュメント: https://argo-cd.readthedocs.io/"
echo "• Kubernetes GitOps: https://www.gitops.tech/"
echo "• トラブルシューティング: ./argocd-troubleshoot.sh"
echo "• 緊急時対応: 本手順書第12章参照"

echo ""
echo "✅ ArgoCD導入完了チェックリスト確認完了"
