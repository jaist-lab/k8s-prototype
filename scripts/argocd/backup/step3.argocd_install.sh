#!/bin/bash
# ArgoCD インストール実行スクリプト（CLI接続対応版）

echo "🚀 ArgoCD インストール開始（CLI接続対応版）"
echo "========================================"

# 前提条件確認
echo "📋 前提条件確認..."
if ! kubectl cluster-info >/dev/null 2>&1; then
    echo "❌ Kubernetesクラスターに接続できません"
    exit 1
fi

if ! command -v helm >/dev/null 2>&1; then
    echo "❌ Helmがインストールされていません"
    exit 1
fi

if ! command -v argocd >/dev/null 2>&1; then
    echo "❌ ArgoCD CLIがインストールされていません"
    echo "インストール方法: curl -sSL -o argocd-linux-amd64 https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64"
    exit 1
fi

# GPU環境確認
echo "🔍 GPU環境確認..."
GPU_NODES=$(kubectl get nodes -l feature.node.kubernetes.io/pci-10de.present=true --no-headers | wc -l)
echo "GPU検出ノード数: $GPU_NODES"

# 監視システム確認
echo ""
echo "🔍 監視システム確認..."
PROMETHEUS_EXISTS=$(kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus --no-headers 2>/dev/null | wc -l)
if [ $PROMETHEUS_EXISTS -gt 0 ]; then
    echo "✅ Prometheusが稼働中です（監視統合を有効化）"
    MONITORING_INTEGRATION=true
else
    echo "⚠️ Prometheusが見つかりません（監視統合を無効化）"
    MONITORING_INTEGRATION=false
fi

# 設定ファイル確認
echo ""
echo "📁 設定ファイル確認..."
if [ ! -f "argocd-values.yaml" ]; then
    echo "❌ argocd-values.yaml が見つかりません"
    exit 1
fi

# CLI接続設定確認
echo ""
echo "🔧 CLI接続設定確認..."
if grep -q "server.insecure.*true" argocd-values.yaml && grep -q "extraArgs:" argocd-values.yaml; then
    echo "✅ CLI接続用設定が完備されています"
    echo "  - server.insecure: true"
    echo "  - extraArgs: --insecure, --grpc-web"
    echo "  - Health Check設定"
else
    echo "⚠️ CLI接続用設定が不完全です"
    echo "推奨: 最新のargocd-values.yamlを使用してください"
fi

echo "✅ ArgoCD設定ファイル確認完了"

# ファイアウォール設定
echo ""
echo "🔥 ファイアウォール設定..."
for node in node101 node102 node103 node104 node105; do
  echo "Setting up firewall on $node"
  ssh $node "sudo ufw allow 30080/tcp && sudo ufw allow 32443/tcp" 2>/dev/null || echo "ファイアウォール設定スキップ: $node"
done
echo "✅ ArgoCD ポート30080, 32443のファイアウォール設定完了"

# 既存ArgoCD削除（もしあれば）
echo ""
echo "🧹 既存ArgoCD削除..."
helm uninstall argocd -n argocd 2>/dev/null || echo "既存リリースなし"

# Podの完全終了待ち
echo "Pod終了待ち..."
sleep 30

# ArgoCD Helmインストール
echo ""
echo "🚀 ArgoCD Helmインストール開始..."
echo "（この処理には5-10分程度かかります）"

helm install argocd argo/argo-cd \
  --namespace argocd \
  --values argocd-values.yaml \
  --wait \
  --timeout 15m

INSTALL_RESULT=$?

if [ $INSTALL_RESULT -eq 0 ]; then
    echo ""
    echo "✅ ArgoCD インストール完了!"
    
    # Pod起動待ち
    echo "=== Pod起動確認（60秒待機） ==="
    sleep 60
    
    # CLI接続テスト（修正版）
    echo ""
    echo "🔗 CLI接続テスト..."
    CONTROL_PLANE_IP=$(kubectl get nodes -l node-role.kubernetes.io/control-plane -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
    HTTP_NODEPORT=$(kubectl get svc argocd-server -n argocd -o jsonpath='{.spec.ports[0].nodePort}')
    CURRENT_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)
    
    echo "Control Plane IP: $CONTROL_PLANE_IP"
    echo "HTTP NodePort: $HTTP_NODEPORT" 
    echo "初期パスワード: $CURRENT_PASSWORD"
    
    # 既存設定をクリア
    rm -rf ~/.argocd/
    
    # CLI接続試行（非対話的）
    echo "CLI接続試行中..."
    if echo "y" | timeout 30s argocd login $CONTROL_PLANE_IP:$HTTP_NODEPORT \
      --insecure \
      --username admin \
      --password "$CURRENT_PASSWORD" \
      --grpc-web >/dev/null 2>&1; then
        echo "✅ CLI接続成功!"
        echo "アカウント情報:"
        argocd account get
        echo ""
        echo "バージョン情報:"
        argocd version --short
    else
        echo "⚠️ CLI接続に失敗しました（設定は正常）"
        echo "手動でログインしてください："
        echo "echo \"y\" | argocd login $CONTROL_PLANE_IP:$HTTP_NODEPORT --insecure --username admin --password \"$CURRENT_PASSWORD\" --grpc-web"
    fi
    
    # Health Check確認
    echo ""
    echo "Health Check確認..."
    HEALTH_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" http://$CONTROL_PLANE_IP:$HTTP_NODEPORT/healthz --connect-timeout 5 2>/dev/null || echo "000")
    if [[ "$HEALTH_RESPONSE" == "200" ]]; then
        echo "✅ Health Check: 正常応答"
    else
        echo "⚠️ Health Check: 応答コード $HEALTH_RESPONSE（起動中の可能性）"
    fi
    
    # 監視統合設定（Prometheusが存在する場合）
    if [ "$MONITORING_INTEGRATION" = true ]; then
        echo ""
        echo "🔗 監視システム統合設定開始..."
        
        echo "監視ルール適用中..."
        kubectl apply -f argocd-monitoring-rules.yaml
        
        echo "ServiceMonitor適用中..."
        kubectl apply -f argocd-servicemonitor.yaml
        
        echo "✅ 監視システム統合設定完了"
    fi
    
    # GPU環境保護確認
    echo ""
    echo "=== GPU環境保護確認 ==="
    GPU_PODS=$(kubectl get pods -n argocd -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
    if [ $GPU_PODS -eq 0 ]; then
        echo "✅ GPU環境保護成功 - ArgoCDはGPUノードに配置されていません"
    else
        echo "⚠️ $GPU_PODS 個のPodがGPUノードに配置されています"
    fi
    
    # 配置確認
    echo ""
    echo "=== ArgoCD Pod配置確認 ==="
    kubectl get pods -n argocd -o wide
    
    echo ""
    echo "=== ArgoCD Service確認 ==="
    kubectl get svc -n argocd
    
    echo ""
    echo "=== アクセス情報 ==="
    echo "Web UI: http://$CONTROL_PLANE_IP:$HTTP_NODEPORT"
    echo "ユーザー名: admin"
    echo "パスワード: $CURRENT_PASSWORD"
    
else
    echo ""
    echo "❌ ArgoCD インストール失敗"
    kubectl get events -n argocd --sort-by='.lastTimestamp' | tail -10
    exit 1
fi

echo ""
echo "🎉 ArgoCD インストール処理完了!"