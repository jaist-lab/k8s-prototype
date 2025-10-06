#!/bin/bash
# ArgoCD トラブルシューティングスクリプト

echo "🔧 ArgoCD トラブルシューティング"
echo "==========================="

echo "問題の種類を選択してください:"
echo "1: ArgoCD Pod起動失敗"
echo "2: 外部アクセス失敗"
echo "3: Application同期失敗"
echo "4: 監視統合失敗"
echo "5: GPU環境侵害"
echo "6: 全体リセット"
echo "7: 詳細診断"
read -p "選択 (1-7): " choice

case $choice in
    1)
        echo "=== ArgoCD Pod起動失敗修復 ==="
        echo "Pod状態確認..."
        kubectl get pods -n argocd -o wide
        
        echo ""
        echo "失敗Pod再起動中..."
        kubectl delete pods -n argocd --field-selector=status.phase!=Running
        
        echo ""
        echo "イベント確認..."
        kubectl get events -n argocd --sort-by='.lastTimestamp' | tail -10
        
        echo "✅ Pod再起動完了（3分後に再確認してください）"
        ;;
    2)
        echo "=== 外部アクセス失敗修復 ==="
        NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}')
        
        echo "Service確認..."
        kubectl get svc -n argocd argocd-server
        
        echo ""
        echo "ファイアウォール確認・設定..."
        for node in node101 node102 node103 node104 node105; do
            ssh $node "sudo ufw status | grep 32443 || sudo ufw allow 32443/tcp" 2>/dev/null
        done
        
        echo ""
        echo "ポート接続テスト..."
        if timeout 5 bash -c "echo >/dev/tcp/$NODE_IP/32443"; then
            echo "✅ ポート32443接続成功"
        else
            echo "❌ ポート32443接続失敗 - ネットワーク確認が必要"
        fi
        
        echo "✅ 外部アクセス修復完了"
        ;;
    3)
        echo "=== Application同期失敗修復 ==="
        echo "Application一覧..."
        kubectl get applications -n argocd
        
        read -p "対象Applicationを入力してください: " app_name
        if [ -n "$app_name" ]; then
            echo "Application詳細確認..."
            kubectl describe application -n argocd $app_name
            
            echo ""
            echo "手動同期実行..."
            kubectl patch application -n argocd $app_name --type='merge' -p='{"operation": {"sync": {"syncStrategy": {"force": true}}}}'
            
            echo "✅ 手動同期実行完了"
        fi
        ;;
    4)
        echo "=== 監視統合失敗修復 ==="
        echo "ServiceMonitor再作成..."
        kubectl delete servicemonitor -n monitoring -l app.kubernetes.io/name=argocd 2>/dev/null
        kubectl apply -f argocd-servicemonitor.yaml
        
        echo ""
        echo "PrometheusRule再作成..."
        kubectl delete prometheusrule -n monitoring argocd-monitoring-rules 2>/dev/null
        kubectl apply -f argocd-monitoring-rules.yaml
        
        echo ""
        echo "Prometheus設定更新..."
        kubectl patch prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus --type='merge' -p='{
            "spec": {
                "serviceMonitorNamespaceSelector": {
                    "matchNames": ["monitoring", "gpu-operator", "kube-system", "argocd"]
                }
            }
        }'
        
        echo "✅ 監視統合修復完了（5分後に再確認してください）"
        ;;
    5)
        echo "=== GPU環境侵害修復 ==="
        echo "GPU侵害Pod確認..."
        GPU_PODS=$(kubectl get pods -n argocd -o wide | grep -E "(dlcsv1|dlcsv2)")
        
        if [ -n "$GPU_PODS" ]; then
            echo "GPU侵害Pod一覧:"
            echo "$GPU_PODS"
            
            echo ""
            echo "GPU侵害Pod削除中..."
            echo "$GPU_PODS" | awk '{print $1}' | xargs kubectl delete pod -n argocd
            
            echo ""
            echo "設定確認・修正..."
            kubectl get deployment,statefulset -n argocd -o yaml | grep -A 20 -B 5 affinity || echo "affinity設定要確認"
            
            echo "✅ GPU環境侵害修復完了（Pod再配置まで3分程度）"
        else
            echo "✅ GPU環境侵害なし"
        fi
        ;;
    6)
        echo "=== ArgoCD全体リセット ==="
        echo "⚠️ ArgoCDを完全に再インストールします"
        read -p "続行しますか？ (y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo "ArgoCD削除中..."
            helm uninstall argocd -n argocd >/dev/null 2>&1
            kubectl delete namespace argocd >/dev/null 2>&1
            sleep 30
            
            echo "ArgoCD再インストール中..."
            kubectl create namespace argocd
            helm install argocd argo/argo-cd --namespace argocd --values argocd-values.yaml --wait
            
            echo "✅ 全体リセット完了（10分後に再確認してください）"
        else
            echo "❌ 全体リセットをキャンセルしました"
        fi
        ;;
    7)
        echo "=== 詳細診断実行 ==="
        
        echo "ArgoCD Pod詳細状況:"
        kubectl get pods -n argocd -o custom-columns="NAME:.metadata.name,STATUS:.status.phase,NODE:.spec.nodeName,READY:.status.containerStatuses[0].ready"
        
        echo ""
        echo "ArgoCD Service詳細状況:"
        kubectl describe svc -n argocd argocd-server | grep -A 10 -B 5 "Port\|Endpoints"
        
        echo ""
        echo "ArgoCD設定確認:"
        kubectl get configmap -n argocd argocd-cmd-params-cm -o yaml | grep -A 20 data
        
        echo ""
        echo "ArgoCD最新ログ:"
        ARGOCD_POD=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server --no-headers | head -1 | awk '{print $1}')
        if [ -n "$ARGOCD_POD" ]; then
            kubectl logs -n argocd $ARGOCD_POD --tail=20
        fi
        
        echo ""
        echo "Network診断:"
        NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}')
        echo "ポート32443テスト:"
        timeout 5 bash -c "echo >/dev/tcp/$NODE_IP/32443" && echo "✅ 成功" || echo "❌ 失敗"
        
        echo "✅ 詳細診断完了"
        ;;
    *)
        echo "無効な選択です"
        ;;
esac

echo ""
echo "修復後の確認方法:"
echo "  ./argocd-verification.sh"
```

### 13. ArgoCD運用スクリプト

```bash
#!/bin/bash
# ArgoCD運用管理スクリプト

echo "⚙️ ArgoCD運用管理"
echo "================="

show_menu() {
    echo ""
    echo "=== 運用メニュー ==="
    echo "1) ArgoCD状態確認"
    echo "2) Application一覧表示"
    echo "3) Application手動同期"
    echo "4) Repository追加"
    echo "5) 監視状況確認"
    echo "6) バックアップ作成"
    echo "7) ログ確認"
    echo "8) 終了"
    echo ""
}

# ArgoCD状態確認
check_argocd_status() {
    echo "📊 ArgoCD状態確認"
    echo "================"
    
    echo "Pod状況:"
    kubectl get pods -n argocd -o wide
    
    echo ""
    echo "Service状況:"
    kubectl get svc -n argocd
    
    echo ""
    echo "Application状況:"
    kubectl get applications -n argocd -o custom-columns="NAME:.metadata.name,STATUS:.status.sync.status,HEALTH:.status.health.status,LAST-SYNC:.status.operationState.finishedAt"
}

# Application一覧表示
list_applications() {
    echo "📋 Application一覧"
    echo "=================="
    
    kubectl get applications -n argocd -o wide
    
    echo ""
    echo "詳細情報が必要な場合:"
    echo "kubectl describe application -n argocd <application-name>"
}

# Application手動同期
manual_sync() {
    echo "🔄 Application手動同期"
    echo "==================="
    
    kubectl get applications -n argocd -o name | sed 's/application.argoproj.io\///'
    echo ""
    read -p "同期するApplicationを入力してください: " app_name
    
    if [ -n "$app_name" ]; then
        echo "手動同期実行中..."
        if command -v argocd >/dev/null 2>&1; then
            argocd app sync $app_name
        else
            kubectl patch application -n argocd $app_name --type='merge' -p='{"spec":{"syncPolicy":{"automated":null}}}'
            kubectl patch application -n argocd $app_name --type='merge' -p='{"operation":{"sync":{"syncStrategy":{"force":true}}}}'
        fi
        echo "✅ 手動同期完了"
    fi
}

# Repository追加（続き）
add_repository() {
    echo "📚 Repository追加"
    echo "================"
    
    read -p "Repository URL: " repo_url
    read -p "Repository Type (git/helm): " repo_type
    read -p "Username (optional): " username
    read -s -p "Password/Token (optional): " password
    echo
    
    if [ -n "$repo_url" ]; then
        REPO_NAME=$(echo $repo_url | sed 's/.*\///' | sed 's/\.git$//')
        
        # Secret作成
        kubectl create secret generic repo-$REPO_NAME \
            --namespace=argocd \
            --from-literal=type=$repo_type \
            --from-literal=url=$repo_url \
            --from-literal=username="$username" \
            --from-literal=password="$password" \
            --dry-run=client -o yaml | \
        kubectl label --local -f - argocd.argoproj.io/secret-type=repository -o yaml | \
        kubectl apply -f -
        
        echo "✅ Repository $REPO_NAME 追加完了"
    fi
}

# 監視状況確認
check_monitoring() {
    echo "📊 ArgoCD監視状況確認"
    echo "==================="
    
    echo "ServiceMonitor状況:"
    kubectl get servicemonitor -n monitoring | grep argocd
    
    echo ""
    echo "PrometheusRule状況:"
    kubectl get prometheusrule -n monitoring | grep argocd
    
    echo ""
    echo "現在のアラート:"
    PROMETHEUS_POD=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers | head -1 | awk '{print $1}')
    if [ -n "$PROMETHEUS_POD" ]; then
        kubectl exec -n monitoring $PROMETHEUS_POD -c prometheus -- wget -qO- 'http://localhost:9090/api/v1/query?query=ALERTS{alertname=~"ArgoCD.*"}' 2>/dev/null | grep -o '"alertname":"[^"]*"' || echo "アクティブなアラートなし"
    fi
}

# バックアップ作成
create_backup() {
    echo "💾 ArgoCD設定バックアップ"
    echo "======================="
    
    BACKUP_DIR=~/argocd-backup-$(date +%Y%m%d-%H%M%S)
    mkdir -p $BACKUP_DIR
    
    echo "Application設定バックアップ中..."
    kubectl get applications -n argocd -o yaml > $BACKUP_DIR/applications.yaml
    
    echo "Repository設定バックアップ中..."
    kubectl get secrets -n argocd -l argocd.argoproj.io/secret-type=repository -o yaml > $BACKUP_DIR/repositories.yaml
    
    echo "ArgoCD設定バックアップ中..."
    kubectl get configmaps,secrets -n argocd -o yaml > $BACKUP_DIR/argocd-config.yaml
    
    echo "Helm Values保存中..."
    helm get values argocd -n argocd > $BACKUP_DIR/helm-values.yaml
    
    echo "✅ バックアップ作成完了: $BACKUP_DIR"
}

# ログ確認
check_logs() {
    echo "📋 ArgoCD ログ確認"
    echo "=================="
    
    echo "ArgoCD Server ログ:"
    ARGOCD_SERVER=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server --no-headers | head -1 | awk '{print $1}')
    if [ -n "$ARGOCD_SERVER" ]; then
        kubectl logs -n argocd $ARGOCD_SERVER --tail=20
    fi
    
    echo ""
    echo "Application Controller ログ:"
    ARGOCD_CONTROLLER=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-application-controller --no-headers | head -1 | awk '{print $1}')
    if [ -n "$ARGOCD_CONTROLLER" ]; then
        kubectl logs -n argocd $ARGOCD_CONTROLLER --tail=20
    fi
}

# メインループ
while true; do
    show_menu
    read -p "選択してください (1-8): " choice
    
    case $choice in
        1) check_argocd_status ;;
        2) list_applications ;;
        3) manual_sync ;;
        4) add_repository ;;
        5) check_monitoring ;;
        6) create_backup ;;
        7) check_logs ;;
        8) echo "終了します"; exit 0 ;;
        *) echo "無効な選択です" ;;
    esac
    
    read -p "Enterで続行..."
done
