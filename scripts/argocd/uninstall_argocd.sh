#!/bin/bash
# ArgoCD 完全アンインストールスクリプト
# GPU環境保護設定と監視統合も含めて完全削除

set -e

echo "🗑️  ArgoCD 完全アンインストール開始"
echo "=================================="

# 確認プロンプト
read -p "⚠️  本当にArgoCDを完全削除しますか？ (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    echo "❌ アンインストールをキャンセルしました"
    exit 0
fi

echo ""
echo "📋 現在のArgoCD状態確認..."

# ArgoCD Pod状態確認
echo "=== 現在のArgoCD Pods ==="
kubectl get pods -n argocd 2>/dev/null || echo "ArgoCDネームスペースが存在しません"

# ArgoCD Applications確認
echo ""
echo "=== 管理中のApplications ==="
if kubectl get applications -n argocd 2>/dev/null; then
    echo ""
    read -p "⚠️  管理中のApplicationsが存在します。先に削除しますか？ (yes/no): " DELETE_APPS
    if [ "$DELETE_APPS" = "yes" ]; then
        echo "Applications削除中..."
        kubectl delete applications --all -n argocd --timeout=300s
        echo "✅ Applications削除完了"
    fi
fi

echo ""
echo "🛑 ArgoCD アンインストール開始..."

# Step 1: ArgoCD CLI接続クリア
echo ""
echo "1️⃣  ArgoCD CLI設定クリア..."
rm -rf ~/.argocd/
echo "✅ CLI設定削除完了"

# Step 2: Helm リリース削除
echo ""
echo "2️⃣  Helm リリース削除..."
if helm list -n argocd | grep -q argocd; then
    echo "ArgoCD Helmリリース削除中..."
    helm uninstall argocd -n argocd --timeout=600s
    echo "✅ Helmリリース削除完了"
else
    echo "ℹ️  Helmリリースが見つかりません"
fi

# Step 3: ArgoCD CRDs削除
echo ""
echo "3️⃣  ArgoCD CRDs削除..."
echo "CRDs一覧確認中..."
ARGOCD_CRDS=$(kubectl get crd | grep argoproj.io | awk '{print $1}' || echo "")

if [ -n "$ARGOCD_CRDS" ]; then
    echo "削除対象CRDs:"
    echo "$ARGOCD_CRDS"
    
    # CRDsに含まれるリソースを先に削除
    echo ""
    echo "CRDリソース削除中..."
    for crd in $ARGOCD_CRDS; do
        echo "  - $crd のリソース削除中..."
        kubectl delete $crd --all --all-namespaces --timeout=300s 2>/dev/null || echo "    リソースなし"
    done
    
    # CRDs削除
    echo ""
    echo "CRDs削除中..."
    kubectl delete crd $ARGOCD_CRDS --timeout=300s
    echo "✅ CRDs削除完了"
else
    echo "ℹ️  ArgoCD CRDsが見つかりません"
fi

# Step 4: 監視統合設定削除
echo ""
echo "4️⃣  監視統合設定削除..."

# ServiceMonitor削除
echo "ServiceMonitor削除中..."
kubectl delete servicemonitor -n monitoring argocd-metrics argocd-server-metrics argocd-repo-server-metrics 2>/dev/null || echo "ServiceMonitorなし"

# PrometheusRule削除
echo "PrometheusRule削除中..."
kubectl delete prometheusrule -n monitoring argocd-monitoring-rules 2>/dev/null || echo "PrometheusRuleなし"

echo "✅ 監視統合設定削除完了"

# Step 5: 永続化データ削除
echo ""
echo "5️⃣  永続化データ削除..."

# PVCs削除
echo "PVC削除中..."
ARGOCD_PVCS=$(kubectl get pvc -n argocd --no-headers 2>/dev/null | awk '{print $1}' || echo "")
if [ -n "$ARGOCD_PVCS" ]; then
    kubectl delete pvc -n argocd $ARGOCD_PVCS --timeout=300s
    echo "✅ PVC削除完了"
else
    echo "ℹ️  PVCが見つかりません"
fi

# Step 6: Secret削除（Repository設定など）
echo ""
echo "6️⃣  ArgoCD Secrets削除..."
ARGOCD_SECRETS=$(kubectl get secrets -n argocd -l argocd.argoproj.io/secret-type --no-headers 2>/dev/null | awk '{print $1}' || echo "")
if [ -n "$ARGOCD_SECRETS" ]; then
    echo "ArgoCD関連Secret削除中..."
    kubectl delete secrets -n argocd $ARGOCD_SECRETS
    echo "✅ Secrets削除完了"
else
    echo "ℹ️  ArgoCD Secretsが見つかりません"
fi

# Step 7: ConfigMaps削除
echo ""
echo "7️⃣  ArgoCD ConfigMaps削除..."
ARGOCD_CONFIGMAPS=$(kubectl get configmaps -n argocd --no-headers 2>/dev/null | awk '{print $1}' || echo "")
if [ -n "$ARGOCD_CONFIGMAPS" ]; then
    echo "ConfigMaps削除中..."
    kubectl delete configmaps -n argocd $ARGOCD_CONFIGMAPS
    echo "✅ ConfigMaps削除完了"
else
    echo "ℹ️  ConfigMapsが見つかりません"
fi

# Step 8: ネームスペース削除
echo ""
echo "8️⃣  ネームスペース削除..."
if kubectl get namespace argocd >/dev/null 2>&1; then
    echo "argoCDネームスペース削除中（最大5分待機）..."
    kubectl delete namespace argocd --timeout=300s
    echo "✅ ネームスペース削除完了"
else
    echo "ℹ️  argoCDネームスペースが既に削除されています"
fi

# Step 9: ファイアウォール設定削除
echo ""
echo "9️⃣  ファイアウォール設定削除..."
for node in node101 node102 node103 node104 node105; do
    echo "Removing firewall rules on $node"
    ssh $node "sudo ufw delete allow 30080/tcp && sudo ufw delete allow 32443/tcp" 2>/dev/null || echo "ファイアウォール削除スキップ: $node"
done
echo "✅ ファイアウォール設定削除完了"

# Step 10: Helmリポジトリ削除（オプション）
echo ""
echo "🔟 Helmリポジトリ削除..."
read -p "ArgoCD Helmリポジトリも削除しますか？ (yes/no): " DELETE_HELM_REPO
if [ "$DELETE_HELM_REPO" = "yes" ]; then
    helm repo remove argo 2>/dev/null || echo "Helmリポジトリが見つかりません"
    echo "✅ Helmリポジトリ削除完了"
fi

# Step 11: 最終確認
echo ""
echo "🔍 削除確認..."

# 残存リソース確認
echo "=== 残存確認 ==="
echo "Namespace確認:"
kubectl get namespace argocd 2>/dev/null || echo "✅ Namespace削除済み"

echo ""
echo "CRDs確認:"
kubectl get crd | grep argoproj.io 2>/dev/null || echo "✅ CRDs削除済み"

echo ""
echo "ServiceMonitor確認:"
kubectl get servicemonitor -n monitoring | grep argocd 2>/dev/null || echo "✅ ServiceMonitor削除済み"

echo ""
echo "PrometheusRule確認:"
kubectl get prometheusrule -n monitoring | grep argocd 2>/dev/null || echo "✅ PrometheusRule削除済み"

# Step 12: クリーンアップスクリプト（強制削除用）
echo ""
echo "📝 強制クリーンアップスクリプト生成..."
cat > argocd_force_cleanup.sh << 'EOF'
#!/bin/bash
# ArgoCD 強制クリーンアップ（Stuck状態解除用）
echo "🚨 ArgoCD 強制クリーンアップ実行"

# Finalizer削除でStuck解除
kubectl patch crd applications.argoproj.io -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null
kubectl patch crd applicationsets.argoproj.io -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null
kubectl patch crd appprojects.argoproj.io -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null

# ネームスペース強制削除
kubectl patch namespace argocd -p '{"metadata":{"finalizers":[]}}' --type=merge 2>/dev/null

# 残存Pod強制削除
kubectl delete pods --all -n argocd --force --grace-period=0 2>/dev/null

echo "✅ 強制クリーンアップ完了"
EOF

chmod +x argocd_force_cleanup.sh
echo "✅ 強制クリーンアップスクリプト生成完了: argocd_force_cleanup.sh"

echo ""
echo "🎉 ArgoCD アンインストール完了!"
echo ""
echo "📊 削除サマリー:"
echo "  ✅ Helmリリース削除"
echo "  ✅ CRDs削除"
echo "  ✅ 監視統合設定削除"
echo "  ✅ 永続化データ削除"
echo "  ✅ Secrets削除"
echo "  ✅ ConfigMaps削除"
echo "  ✅ ネームスペース削除"
echo "  ✅ ファイアウォール設定削除"
echo "  ✅ CLI設定削除"
echo ""
echo "💡 もし削除がうまくいかない場合は以下を実行してください:"
echo "   ./argocd_force_cleanup.sh"
echo ""
echo "🔄 再インストールする場合は以下の順序で実行してください:"
echo "   1. ./step1.argocd_namespace.sh"
echo "   2. ./step2.argocd_add_repository.sh" 
echo "   3. ./step3.argocd_install.sh"