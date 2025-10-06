#!/bin/bash
# ArgoCD総合動作確認スクリプト

echo "🔍 ArgoCD総合動作確認"
echo "==================="

# 基本情報収集
NODE_IP=$(kubectl get nodes node101 -o jsonpath='{.status.addresses[0].address}' 2>/dev/null)
PROMETHEUS_EXISTS=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers 2>/dev/null | wc -l)

echo "=== 📊 基本状況確認 ==="
echo "クラスターアクセス: $(kubectl cluster-info --request-timeout=5s >/dev/null 2>&1 && echo '✅ 成功' || echo '❌ 失敗')"
echo "監視システム: $([ $PROMETHEUS_EXISTS -gt 0 ] && echo '✅ 検出済み' || echo 'ℹ️ 未検出')"
echo "ArgoCD URL: https://$NODE_IP:32443"

# ArgoCD Pod状態確認
echo ""
echo "=== 🚀 ArgoCD Pod状態確認 ==="
kubectl get pods -n argocd -o custom-columns="NAME:.metadata.name,STATUS:.status.phase,NODE:.spec.nodeName" --no-headers | while read name status node; do
    if [[ "$status" == "Running" ]]; then
        echo "✅ $name -> $node"
    else
        echo "⚠️ $name -> $status ($node)"
    fi
done

# GPU環境保護確認
echo ""
echo "=== 🛡️ GPU環境保護確認 ==="
GPU_ARGOCD_PODS=$(kubectl get pods -n argocd -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
if [ $GPU_ARGOCD_PODS -eq 0 ]; then
    echo "✅ GPU環境保護成功（ArgoCD PodはGPUノードに配置されていません）"
else
    echo "⚠️ $GPU_ARGOCD_PODS 個のArgoCD PodがGPUノードに配置されています"
    kubectl get pods -n argocd -o wide | grep -E "(dlcsv1|dlcsv2)"
fi

# サービス状態確認
echo ""
echo "=== 🌐 ArgoCD Service確認 ==="
kubectl get svc -n argocd -o custom-columns="NAME:.metadata.name,TYPE:.spec.type,PORT:.spec.ports[0].nodePort" --no-headers | while read name type port; do
    if [[ "$type" == "NodePort" ]] && [[ -n "$port" ]]; then
        echo "✅ $name: $type:$port"
    else
        echo "ℹ️ $name: $type"
    fi
done

# 外部アクセス確認
echo ""
echo "=== 🔗 外部アクセス確認 ==="
if timeout 10 bash -c "echo >/dev/tcp/$NODE_IP/32443" 2>/dev/null; then
    echo "✅ ArgoCD外部アクセス可能: https://$NODE_IP:32443"
    
    # HTTPSレスポンス確認
    HTTPS_RESPONSE=$(curl -k -s -o /dev/null -w "%{http_code}" https://$NODE_IP:32443/healthz --connect-timeout 5 2>/dev/null || echo "000")
    if [[ "$HTTPS_RESPONSE" == "200" ]]; then
        echo "✅ ArgoCD Health Check: 正常応答"
    else
        echo "⚠️ ArgoCD Health Check: 応答コード $HTTPS_RESPONSE"
    fi
else
    echo "❌ ArgoCD外部アクセス失敗（ファイアウォール確認が必要）"
fi

# ArgoCD内部接続確認
echo ""
echo "=== 🔧 ArgoCD内部接続確認 ==="
ARGOCD_SERVER_POD=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server --no-headers | head -1 | awk '{print $1}')
if [ -n "$ARGOCD_SERVER_POD" ]; then
    echo "ArgoCD Server Pod: $ARGOCD_SERVER_POD"
    
    # 内部Health Check
    INTERNAL_HEALTH=$(kubectl exec -n argocd $ARGOCD_SERVER_POD -- wget -qO- http://localhost:8080/healthz 2>/dev/null || echo "FAIL")
    if [[ "$INTERNAL_HEALTH" == *"ok"* ]]; then
        echo "✅ ArgoCD内部Health Check: 正常"
    else
        echo "⚠️ ArgoCD内部Health Check: 要確認"
    fi
else
    echo "❌ ArgoCD Server Pod未発見"
fi

# CLI接続確認
echo ""
echo "=== 🖥️ ArgoCD CLI接続確認 ==="
if command -v argocd >/dev/null 2>&1; then
    echo "ArgoCD CLI: ✅ インストール済み"
    
    # ログインテスト
    if argocd login $NODE_IP:32443 --username admin --password gpu-admin-2024 --insecure --grpc-web 2>/dev/null; then
        echo "ArgoCD CLI ログイン: ✅ 成功"
        
        # バージョン確認
        CLI_VERSION=$(argocd version --client --short 2>/dev/null || echo "バージョン取得失敗")
        echo "ArgoCD CLI バージョン: $CLI_VERSION"
        
        # Application一覧確認
        APP_COUNT=$(argocd app list -o name 2>/dev/null | wc -l || echo "0")
        echo "登録Application数: $APP_COUNT"
        
    else
        echo "ArgoCD CLI ログイン: ⚠️ 失敗（UIアクセスは可能）"
    fi
else
    echo "ArgoCD CLI: ℹ️ 未インストール"
fi

# 監視統合確認（Prometheusが存在する場合のみ）
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    echo ""
    echo "=== 📊 監視統合確認 ==="
    
    # ServiceMonitor確認
    SERVICEMONITOR_COUNT=$(kubectl get servicemonitor -n monitoring | grep argocd | wc -l)
    echo "ArgoCD ServiceMonitor数: $([ $SERVICEMONITOR_COUNT -gt 0 ] && echo "✅ ${SERVICEMONITOR_COUNT}個" || echo "❌ 0個")"
    
    if [ $SERVICEMONITOR_COUNT -gt 0 ]; then
        # Prometheus Target確認
        echo "Target確認中（30秒待機）..."
        sleep 30
        PROMETHEUS_POD=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers | head -1 | awk '{print $1}')
        if [ -n "$PROMETHEUS_POD" ]; then
            ARGOCD_TARGET_COUNT=$(kubectl exec -n monitoring $PROMETHEUS_POD -c prometheus -- wget -qO- 'http://localhost:9090/api/v1/targets' 2>/dev/null | grep -c "argocd" 2>/dev/null || echo "0")
            echo "Prometheus Target: $([ $ARGOCD_TARGET_COUNT -gt 0 ] && echo "✅ ${ARGOCD_TARGET_COUNT}個検出" || echo "⚠️ 未検出")"
            
            # ArgoCD メトリクス取得確認
            if [ $ARGOCD_TARGET_COUNT -gt 0 ]; then
                echo "メトリクス取得確認中（20秒待機）..."
                sleep 20
                ARGOCD_METRICS_COUNT=$(kubectl exec -n monitoring $PROMETHEUS_POD -c prometheus -- wget -qO- 'http://localhost:9090/api/v1/query?query=argocd_app_info' 2>/dev/null | grep -c "argocd_app_info" 2>/dev/null || echo "0")
                echo "ArgoCD メトリクス取得: $([ $ARGOCD_METRICS_COUNT -gt 0 ] && echo "✅ ${ARGOCD_METRICS_COUNT}個" || echo "⚠️ 未取得")"
            fi
        fi
    fi
fi

# サンプルApplicationテスト
echo ""
echo "=== 🧪 サンプルApplicationテスト ==="
if [ -f "sample-application.yaml" ]; then
    echo "サンプルApplication作成中..."
    kubectl apply -f sample-application.yaml >/dev/null 2>&1
    
    # Application同期確認
    sleep 30
    if kubectl get application -n argocd sample-nginx >/dev/null 2>&1; then
        APP_STATUS=$(kubectl get application -n argocd sample-nginx -o jsonpath='{.status.sync.status}' 2>/dev/null || echo "Unknown")
        APP_HEALTH=$(kubectl get application -n argocd sample-nginx -o jsonpath='{.status.health.status}' 2>/dev/null || echo "Unknown")
        echo "サンプルApplication: ✅ 作成済み"
        echo "  同期状態: $APP_STATUS"
        echo "  健全性: $APP_HEALTH"
        
        # GPU保護確認
        SAMPLE_PODS=$(kubectl get pods -n default -l app=guestbook-ui -o wide 2>/dev/null | grep -E "(dlcsv1|dlcsv2)" | wc -l || echo "0")
        if [ "$SAMPLE_PODS" -eq 0 ]; then
            echo "  GPU保護: ✅ サンプルアプリはGPUノードを回避"
        else
            echo "  GPU保護: ⚠️ $SAMPLE_PODS 個のPodがGPUノードに配置"
        fi
    else
        echo "サンプルApplication: ❌ 作成失敗"
    fi
else
    echo "サンプルApplication: ℹ️ 設定ファイル未発見（sample-application.yaml）"
fi

echo ""
echo "=== 📊 総合評価 ==="
SUCCESS_SCORE=0

# ArgoCD基本動作確認
RUNNING_PODS=$(kubectl get pods -n argocd --no-headers | grep Running | wc -l)
TOTAL_PODS=$(kubectl get pods -n argocd --no-headers | wc -l)
if [ "$RUNNING_PODS" -eq "$TOTAL_PODS" ] && [ "$TOTAL_PODS" -gt 0 ]; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ ArgoCD基本動作: 成功"
else
    echo "❌ ArgoCD基本動作: 要確認 (Running: $RUNNING_PODS/$TOTAL_PODS)"
fi

# GPU環境保護確認
if [ $GPU_ARGOCD_PODS -eq 0 ]; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ GPU環境保護: 成功"
else
    echo "❌ GPU環境保護: 要確認"
fi

# 外部アクセス確認
if timeout 5 bash -c "echo >/dev/tcp/$NODE_IP/32443" 2>/dev/null; then
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
    echo "✅ 外部アクセス: 成功"
else
    echo "❌ 外部アクセス: 要確認"
fi

# 監視統合確認（任意）
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    if [ $SERVICEMONITOR_COUNT -gt 0 ]; then
        SUCCESS_SCORE=$((SUCCESS_SCORE + 25))
        echo "✅ 監視統合: 成功"
    else
        echo "❌ 監視統合: 要確認"
    fi
else
    SUCCESS_SCORE=$((SUCCESS_SCORE + 25))  # 単体でも成功とみなす
    echo "ℹ️ 監視統合: 対象外（ArgoCD単体）"
fi

echo ""
echo "🎯 総合成功度: ${SUCCESS_SCORE}%"

if [ $SUCCESS_SCORE -eq 100 ]; then
    echo "🎉 ArgoCD導入完全成功！"
elif [ $SUCCESS_SCORE -ge 75 ]; then
    echo "✅ ArgoCD導入成功（一部調整推奨）"
else
    echo "⚠️ ArgoCD導入要確認（詳細診断推奨）"
fi

echo ""
echo "=== 📋 アクセス情報まとめ ==="
echo "ArgoCD UI: https://$NODE_IP:32443"
echo "  ユーザー: admin"
echo "  パスワード: gpu-admin-2024"
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    echo "Prometheus: http://$NODE_IP:32090/targets"
    echo "Grafana: http://$NODE_IP:32000"
fi

echo ""
echo "=== 🔧 次のアクション ==="
echo "1. ArgoCD UIにログインして基本設定確認"
echo "2. リポジトリ接続設定"
echo "3. 最初のApplicationデプロイ"
if [ $SUCCESS_SCORE -lt 80 ]; then
    echo "4. 詳細診断実行: ./argocd-troubleshoot.sh"
fi

echo ""
echo "✅ ArgoCD総合動作確認完了"
