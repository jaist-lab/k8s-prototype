#!/bin/bash
# GPU運用管理スイート

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="/var/log/gpu-operations-$(date +%Y%m%d).log"

# ログ関数
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a $LOG_FILE
}

# 使用法表示
show_usage() {
    cat << EOF
GPU運用管理スイート

使用法: $0 <command> [options]

利用可能なコマンド:
  install                    - GPU Operatorの初回インストール
  uninstall                  - GPU Operatorの完全削除
  status                     - GPU状況の包括的確認
  test                       - GPU機能テスト実行
  monitor                    - GPU使用率監視（リアルタイム）
  troubleshoot [component]   - トラブルシューティング実行
  maintenance                - 定期メンテナンス実行
  backup                     - 設定バックアップ作成
  clean                      - 不要リソースのクリーンアップ
  report                     - GPU使用状況レポート生成

例:
  $0 install                 # 初回インストール
  $0 status                  # 状況確認
  $0 troubleshoot driver     # ドライバー問題診断
  $0 monitor                 # リアルタイム監視
EOF
}

# GPU Operatorインストール
cmd_install() {
    log "🚀 GPU Operator インストール開始"
    
    # 事前確認
    if helm list -n gpu-operator | grep -q gpu-operator; then
        log "⚠️ GPU Operatorは既にインストールされています"
        return 1
    fi
    
    # インストール実行
    log "📦 Helmリポジトリ設定中..."
    helm repo add nvidia https://helm.ngc.nvidia.com/nvidia
    helm repo update
    
    kubectl create namespace gpu-operator --dry-run=client -o yaml | kubectl apply -f -
    
    log "インストール実行中..."
    helm install gpu-operator nvidia/gpu-operator \
        --namespace gpu-operator \
        --values gpu-operator-values.yaml \
        --wait \
        --timeout 20m
    
    log "✅ GPU Operator インストール完了"
    cmd_status
}

# 状況確認
cmd_status() {
    log "📊 GPU状況確認開始"
    
    echo ""
    echo "=== GPU Operator状況 ==="
    kubectl get pods -n gpu-operator -o wide
    
    echo ""
    echo "=== GPUリソース ==="
    kubectl get nodes -l workload-type=gpu-compute -o json | \
        jq -r '.items[] | "\(.metadata.name): GPU=" + (.status.allocatable["nvidia.com/gpu"] // "0")'
    
    echo ""
    echo "=== GPU使用中アプリケーション ==="
    kubectl get pods --all-namespaces -o json | \
        jq -r '.items[] | select(.spec.containers[]?.resources.limits["nvidia.com/gpu"]) | "\(.metadata.namespace)/\(.metadata.name): GPU=" + (.spec.containers[0].resources.limits["nvidia.com/gpu"] // "0") + " on " + (.spec.nodeName // "pending")' || echo "なし"
    
    log "📊 GPU状況確認完了"
}

# 機能テスト
cmd_test() {
    log "🧪 GPU機能テスト開始"
    
    # 基本テスト
    log "基本GPU情報テスト実行中..."
    kubectl run gpu-basic-test --image=nvidia/cuda:11.8-base-ubuntu20.04 \
        --overrides='{
            "spec": {
                "nodeSelector": {"workload-type": "gpu-compute"},
                "tolerations": [
                    {"key": "dedicated", "operator": "Equal", "value": "gpu-compute", "effect": "NoSchedule"},
                    {"key": "nvidia.com/gpu", "operator": "Exists", "effect": "NoSchedule"}
                ],
                "containers": [{
                    "name": "gpu-test",
                    "image": "nvidia/cuda:11.8-base-ubuntu20.04",
                    "resources": {"limits": {"nvidia.com/gpu": "1"}},
                    "command": ["nvidia-smi", "--list-gpus"]
                }],
                "restartPolicy": "Never"
            }
        }' \
        --rm -i --timeout=60s && log "✅ 基本テスト成功" || log "❌ 基本テスト失敗"
    
    log "🧪 GPU機能テスト完了"
}

# リアルタイム監視
cmd_monitor() {
    log "📊 GPU使用率監視開始"
    
    # 監視用Podが存在するか確認
    MONITOR_PODS=($(kubectl get pods -l app=gpu-load-test --no-headers 2>/dev/null | awk '{print $1}'))
    
    if [ ${#MONITOR_PODS[@]} -eq 0 ]; then
        log "監視用Podを作成中..."
        kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: gpu-monitor-temp
  namespace: default
spec:
  replicas: 2
  selector:
    matchLabels:
      app: gpu-monitor-temp
  template:
    metadata:
      labels:
        app: gpu-monitor-temp
    spec:
      nodeSelector:
        workload-type: gpu-compute
      tolerations:
      - key: dedicated
        operator: Equal
        value: gpu-compute
        effect: NoSchedule
      - key: nvidia.com/gpu
        operator: Exists
        effect: NoSchedule
      containers:
      - name: gpu-monitor
        image: nvidia/cuda:11.8-base-ubuntu20.04
        resources:
          limits:
            nvidia.com/gpu: 1
        command: ["/bin/bash", "-c", "while true; do sleep 3600; done"]
EOF
        
        kubectl rollout status deployment/gpu-monitor-temp --timeout=120s
        MONITOR_PODS=($(kubectl get pods -l app=gpu-monitor-temp --no-headers | awk '{print $1}'))
    fi
    
    echo "GPU使用率監視中... (間隔: 5秒)"
    echo "停止するにはCtrl+Cを押してください"
    echo ""
    
    while true; do
        clear
        echo "=== GPU使用率監視 ($(date)) ==="
        echo ""
        
        for pod in "${MONITOR_PODS[@]}"; do
            NODE=$(kubectl get pod $pod -o jsonpath='{.spec.nodeName}' 2>/dev/null)
            echo "[$NODE ($pod)]"
            
            kubectl exec $pod -- nvidia-smi --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total,power.draw --format=csv,noheader,nounits 2>/dev/null | \
                awk -F, '{printf "  GPU: %s\n  温度: %s°C, 使用率: %s%%, メモリ: %s/%sMB, 電力: %sW\n", $1, $2, $3, $4, $5, $6}' || echo "  データ取得失敗"
            echo ""
        done
        
        sleep 5
    done
    
    # 一時的なDeploymentをクリーンアップ
    kubectl delete deployment gpu-monitor-temp --ignore-not-found=true >/dev/null 2>&1
    
    log "📊 GPU使用率監視終了"
}

# バックアップ作成
cmd_backup() {
    log "💾 GPU設定バックアップ作成開始"
    
    BACKUP_DIR="/backup/gpu-operator-$(date +%Y%m%d-%H%M%S)"
    mkdir -p $BACKUP_DIR
    
    # Helm values保存
    helm get values gpu-operator -n gpu-operator > "$BACKUP_DIR/values.yaml" 2>/dev/null || \
        log "⚠️ Helm values取得失敗"
    
    # Kubernetes リソース保存
    kubectl get all -n gpu-operator -o yaml > "$BACKUP_DIR/resources.yaml"
    kubectl get configmaps -n gpu-operator -o yaml > "$BACKUP_DIR/configmaps.yaml"
    kubectl get secrets -n gpu-operator -o yaml > "$BACKUP_DIR/secrets.yaml"
    
    # ノード情報保存
    kubectl get nodes -l workload-type=gpu-compute -o yaml > "$BACKUP_DIR/gpu-nodes.yaml"
    
    log "バックアップ作成完了: $BACKUP_DIR"
    echo $BACKUP_DIR
}

# レポート生成
cmd_report() {
    log "📋 GPU使用状況レポート生成開始"
    
    REPORT_FILE="/tmp/gpu-report-$(date +%Y%m%d-%H%M%S).txt"
    
    {
        echo "GPU使用状況レポート"
        echo "==================="
        echo "生成日時: $(date)"
        echo ""
        
        echo "=== システム情報 ==="
        kubectl version --short
        echo ""
        
        echo "=== GPU Operator情報 ==="
        helm list -n gpu-operator
        echo ""
        
        echo "=== GPUノード情報 ==="
        kubectl get nodes -l workload-type=gpu-compute -o wide
        echo ""
        
        echo "=== GPUリソース ==="
        kubectl get nodes -o json | \
            jq -r '.items[] | select(.metadata.labels["workload-type"]=="gpu-compute") | "\(.metadata.name): GPU=" + (.status.allocatable["nvidia.com/gpu"] // "0")'
        echo ""
        
        echo "=== GPU使用中アプリケーション ==="
        kubectl get pods --all-namespaces -o json | \
            jq -r '.items[] | select(.spec.containers[]?.resources.limits["nvidia.com/gpu"]) | "\(.metadata.namespace)/\(.metadata.name): GPU=" + (.spec.containers[0].resources.limits["nvidia.com/gpu"] // "0") + " on " + (.spec.nodeName // "pending")'
        echo ""
        
        echo "=== GPU Operator Pod状況 ==="
        kubectl get pods -n gpu-operator -o wide
        echo ""
        
        echo "=== 最近のイベント ==="
        kubectl get events -n gpu-operator --sort-by='.lastTimestamp' | tail -10
        
    } > $REPORT_FILE
    
    log "レポート生成完了: $REPORT_FILE"
    echo $REPORT_FILE
}

# クリーンアップ
cmd_clean() {
    log "🧹 GPU関連リソースクリーンアップ開始"
    
    # 完了したPodをクリーンアップ
    log "完了したPodをクリーンアップ中..."
    kubectl delete pods --all-namespaces --field-selector=status.phase=Succeeded --ignore-not-found=true
    kubectl delete pods --all-namespaces --field-selector=status.phase=Failed --ignore-not-found=true
    
    # テストリソースをクリーンアップ
    log "テストリソースをクリーンアップ中..."
    kubectl delete deployment gpu-load-test --ignore-not-found=true
    kubectl delete deployment gpu-monitor-temp --ignore-not-found=true
    kubectl delete pods -l job-name --ignore-not-found=true
    
    # 古いログファイルをクリーンアップ
    log "古いログファイルをクリーンアップ中..."
    find /var/log -name "gpu-*" -type f -mtime +7 -delete 2>/dev/null || true
    find /tmp -name "gpu-*" -type f -mtime +1 -delete 2>/dev/null || true
    
    log "🧹 クリーンアップ完了"
}

# メイン処理
main() {
    if [ $# -eq 0 ]; then
        show_usage
        exit 1
    fi
    
    local command="$1"
    shift
    
    case $command in
        install)
            cmd_install "$@"
            ;;
        uninstall)
            helm uninstall gpu-operator -n gpu-operator 2>/dev/null || true
            kubectl delete namespace gpu-operator --ignore-not-found=true
            log "GPU Operator削除完了"
            ;;
        status)
            cmd_status
            ;;
        test)
            cmd_test "$@"
            ;;
        monitor)
            cmd_monitor "$@"
            ;;
        troubleshoot)
            # トラブルシューティングスクリプト実行
            echo "トラブルシューティング実行中..."
            kubectl delete pods -n gpu-operator --field-selector=status.phase!=Running --ignore-not-found=true
            ;;
        maintenance)
            # メンテナンススクリプト実行
            echo "定期メンテナンス実行中..."
            UNHEALTHY_PODS=$(kubectl get pods -n gpu-operator --no-headers | grep -v Running | awk '{print $1}')
            if [ -n "$UNHEALTHY_PODS" ]; then
                echo "$UNHEALTHY_PODS" | xargs kubectl delete pod -n gpu-operator
                sleep 30
            fi
            cmd_status
            ;;
        backup)
            cmd_backup
            ;;
        clean)
            cmd_clean "$@"
            ;;
        report)
            cmd_report
            ;;
        --help|-h)
            show_usage
            ;;
        *)
            echo "❌ 無効なコマンド: $command"
            show_usage
            exit 1
            ;;
    esac
}

# スクリプト実行
main "$@"