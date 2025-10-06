#!/bin/bash
# uninstall-pytorch-launcher.sh
# PyTorch Job Launcher アンインストールスクリプト
# 設定ファイルは保持し、Kubernetesリソースのみ削除

set -e

# 色付きログ用の関数
log_info() { echo -e "\033[1;34m[INFO]\033[0m $1"; }
log_success() { echo -e "\033[1;32m[SUCCESS]\033[0m $1"; }
log_warn() { echo -e "\033[1;33m[WARN]\033[0m $1"; }
log_error() { echo -e "\033[1;31m[ERROR]\033[0m $1"; }

# 設定
NAMESPACE=${NAMESPACE:-ml-training}
KEEP_NAMESPACE=${KEEP_NAMESPACE:-true}
KEEP_STORAGE=${KEEP_STORAGE:-true}
KEEP_TRAINING_OPERATOR=${KEEP_TRAINING_OPERATOR:-true}
FORCE=${FORCE:-false}

log_info "🗑️ PyTorch Job Launcher アンインストール開始"
echo "設定情報:"
echo "  - Namespace: $NAMESPACE"
echo "  - Namespace保持: $KEEP_NAMESPACE"
echo "  - ストレージ保持: $KEEP_STORAGE" 
echo "  - Training Operator保持: $KEEP_TRAINING_OPERATOR"
echo "  - 強制実行: $FORCE"
echo ""

# 確認プロンプト
confirm_uninstall() {
    if [ "$FORCE" = "true" ]; then
        log_warn "強制実行モードでアンインストールを開始します"
        return
    fi
    
    echo "⚠️  以下のリソースが削除されます:"
    echo "   - PyTorchJob Launcher のデプロイメント"
    echo "   - API & Frontend サービス"
    echo "   - Ingress設定"
    echo "   - 実行中のPyTorchJob"
    if [ "$KEEP_STORAGE" = "false" ]; then
        echo "   - 共有ストレージ (PVC)"
    fi
    if [ "$KEEP_NAMESPACE" = "false" ]; then
        echo "   - Namespace: $NAMESPACE"
    fi
    if [ "$KEEP_TRAINING_OPERATOR" = "false" ]; then
        echo "   - Kubeflow Training Operator"
    fi
    echo ""
    echo "📁 保持されるもの:"
    echo "   - 設定ファイル (k8s/, backend/, frontend/)"
    echo "   - Docker イメージ"
    if [ "$KEEP_STORAGE" = "true" ]; then
        echo "   - 共有ストレージデータ"
    fi
    echo ""
    
    read -p "アンインストールを実行しますか？ [y/N]: " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "アンインストールがキャンセルされました"
        exit 0
    fi
}

# kubectl接続確認
check_kubernetes_connection() {
    log_info "📋 Kubernetes接続確認..."
    
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl が見つかりません"
        exit 1
    fi
    
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Kubernetesクラスターに接続できません"
        exit 1
    fi
    
    # Namespace存在確認
    if ! kubectl get namespace "$NAMESPACE" &> /dev/null; then
        log_warn "Namespace '$NAMESPACE' が見つかりません"
        return 1
    fi
    
    log_success "Kubernetes接続確認完了"
    return 0
}

# 実行中のPyTorchJobを停止
stop_running_jobs() {
    log_info "🛑 実行中のPyTorchJob停止..."
    
    # PyTorchJob一覧取得
    JOBS=$(kubectl get pytorchjobs -n "$NAMESPACE" --no-headers 2>/dev/null | awk '{print $1}' || true)
    
    if [ -z "$JOBS" ]; then
        log_info "実行中のPyTorchJobはありません"
        return
    fi
    
    echo "実行中のPyTorchJob:"
    kubectl get pytorchjobs -n "$NAMESPACE" --no-headers | while read job status age; do
        echo "  - $job ($status, $age)"
    done
    
    if [ "$FORCE" = "false" ]; then
        read -p "これらのJobを削除しますか？ [y/N]: " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_warn "PyTorchJobの削除をスキップしました"
            return
        fi
    fi
    
    # Job削除実行
    for job in $JOBS; do
        log_info "PyTorchJob削除中: $job"
        kubectl delete pytorchjob "$job" -n "$NAMESPACE" --timeout=60s || true
    done
    
    # 削除完了まで待機
    log_info "PyTorchJob削除完了まで待機..."
    timeout=60
    while [ $timeout -gt 0 ]; do
        remaining=$(kubectl get pytorchjobs -n "$NAMESPACE" --no-headers 2>/dev/null | wc -l || echo "0")
        if [ "$remaining" -eq 0 ]; then
            break
        fi
        echo "残り${remaining}個のJobが削除待ち... (${timeout}s)"
        sleep 5
        timeout=$((timeout-5))
    done
    
    log_success "PyTorchJob停止完了"
}

# アプリケーションリソース削除
remove_application_resources() {
    log_info "🗂️ アプリケーションリソース削除..."
    
    # Ingress削除
    log_info "Ingress削除中..."
    kubectl delete ingress pytorch-job-ui-ingress -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    
    # Service削除
    log_info "Service削除中..."
    kubectl delete service pytorch-job-api-service -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    kubectl delete service pytorch-job-frontend-service -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    
    # Deployment削除
    log_info "Deployment削除中..."
    kubectl delete deployment pytorch-job-api -n "$NAMESPACE" --ignore-not-found=true --timeout=120s
    kubectl delete deployment pytorch-job-frontend -n "$NAMESPACE" --ignore-not-found=true --timeout=120s
    
    # Pod強制削除（残存している場合）
    REMAINING_PODS=$(kubectl get pods -n "$NAMESPACE" -l app=pytorch-job-api --no-headers 2>/dev/null | awk '{print $1}' || true)
    REMAINING_PODS="$REMAINING_PODS $(kubectl get pods -n "$NAMESPACE" -l app=pytorch-job-frontend --no-headers 2>/dev/null | awk '{print $1}' || true)"
    
    if [ -n "$REMAINING_PODS" ]; then
        log_warn "残存Pod強制削除中..."
        for pod in $REMAINING_PODS; do
            kubectl delete pod "$pod" -n "$NAMESPACE" --force --grace-period=0 || true
        done
    fi
    
    log_success "アプリケーションリソース削除完了"
}

# ConfigMaps削除
remove_configmaps() {
    log_info "📄 ConfigMaps削除..."
    
    kubectl delete configmap benchmark-config -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    kubectl delete configmap frontend-nginx-config -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    
    log_success "ConfigMaps削除完了"
}

# RBAC削除
remove_rbac() {
    log_info "🔐 RBAC削除..."
    
    kubectl delete rolebinding pytorch-job-launcher-binding -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    kubectl delete role pytorch-job-manager -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    kubectl delete serviceaccount pytorch-job-launcher -n "$NAMESPACE" --ignore-not-found=true --timeout=30s
    
    log_success "RBAC削除完了"
}

# 共有ストレージ削除
remove_storage() {
    if [ "$KEEP_STORAGE" = "true" ]; then
        log_info "💾 共有ストレージは保持されます"
        return
    fi
    
    log_warn "💾 共有ストレージ削除..."
    log_warn "⚠️  保存されたデータが失われます！"
    
    if [ "$FORCE" = "false" ]; then
        read -p "本当に共有ストレージを削除しますか？ [y/N]: " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "共有ストレージの削除をスキップしました"
            return
        fi
    fi
    
    kubectl delete pvc shared-pvc -n "$NAMESPACE" --ignore-not-found=true --timeout=120s
    
    log_success "共有ストレージ削除完了"
}

# Training Operator削除
remove_training_operator() {
    if [ "$KEEP_TRAINING_OPERATOR" = "true" ]; then
        log_info "🔧 Training Operatorは保持されます"
        return
    fi
    
    log_warn "🔧 Kubeflow Training Operator削除..."
    log_warn "⚠️  他のPyTorchJobも影響を受けます！"
    
    if [ "$FORCE" = "false" ]; then
        read -p "本当にTraining Operatorを削除しますか？ [y/N]: " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "Training Operatorの削除をスキップしました"
            return
        fi
    fi
    
    # Training Operator削除
    log_info "Training Operator削除中..."
    kubectl delete -k "github.com/kubeflow/training-operator/manifests/overlays/standalone?ref=v1.5.0" --ignore-not-found=true --timeout=120s
    
    # kubeflow namespace削除（他に何もない場合）
    if kubectl get all -n kubeflow --no-headers 2>/dev/null | grep -q .; then
        log_info "kubeflow namespaceには他のリソースが残っているため保持されます"
    else
        kubectl delete namespace kubeflow --ignore-not-found=true --timeout=60s
        log_info "kubeflow namespace削除完了"
    fi
    
    log_success "Training Operator削除完了"
}

# Namespace削除
remove_namespace() {
    if [ "$KEEP_NAMESPACE" = "true" ]; then
        log_info "�� Namespace '$NAMESPACE' は保持されます"
        return
    fi
    
    log_warn "📦 Namespace削除: $NAMESPACE"
    log_warn "⚠️  Namespace内のすべてのリソースが削除されます！"
    
    if [ "$FORCE" = "false" ]; then
        read -p "本当にNamespace '$NAMESPACE' を削除しますか？ [y/N]: " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "Namespaceの削除をスキップしました"
            return
        fi
    fi
    
    kubectl delete namespace "$NAMESPACE" --timeout=300s
    
    log_success "Namespace削除完了"
}

# リソース確認
verify_cleanup() {
    log_info "🔍 削除確認..."
    
    if kubectl get namespace "$NAMESPACE" &> /dev/null; then
        echo "📦 Namespace '$NAMESPACE' の残存リソース:"
        kubectl get all -n "$NAMESPACE" --no-headers 2>/dev/null || echo "  なし"
        
        echo "📄 ConfigMaps:"
        kubectl get configmaps -n "$NAMESPACE" --no-headers 2>/dev/null || echo "  なし"
        
        echo "💾 PVC:"
        kubectl get pvc -n "$NAMESPACE" --no-headers 2>/dev/null || echo "  なし"
        
        echo "🔐 ServiceAccounts:"
        kubectl get serviceaccounts -n "$NAMESPACE" --no-headers 2>/dev/null || echo "  なし"
    else
        log_info "Namespace '$NAMESPACE' は削除されました"
    fi
    
    echo ""
    echo "🔧 Training Operator状況:"
    if kubectl get deployment training-operator -n kubeflow &> /dev/null; then
        echo "  ✅ Training Operator は稼働中"
    else
        echo "  ❌ Training Operator は削除済み"
    fi
    
    log_success "削除確認完了"
}

# 設定ファイル情報表示
show_preserved_files() {
    log_info "📁 保持されたファイル:"
    
    if [ -d "k8s" ]; then
        echo "  📂 k8s/"
        ls k8s/ 2>/dev/null | sed 's/^/    /' || echo "    (空)"
    fi
    
    if [ -d "backend" ]; then
        echo "  📂 backend/"
        ls backend/ 2>/dev/null | sed 's/^/    /' || echo "    (空)"
    fi
    
    if [ -d "frontend" ]; then
        echo "  📂 frontend/"
        ls frontend/ 2>/dev/null | sed 's/^/    /' || echo "    (空)"
    fi
    
    echo ""
    log_info "💡 再インストール方法:"
    echo "  ./setup-pytorch-launcher.sh"
    echo ""
    log_info "💡 設定ファイルも削除する場合:"
    echo "  rm -rf k8s/ backend/ frontend/ docker/"
}

# Docker イメージクリーンアップ（オプション）
cleanup_docker_images() {
    if [ "$FORCE" = "false" ]; then
        echo ""
        read -p "🐳 Docker イメージも削除しますか？ [y/N]: " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "Docker イメージは保持されます"
            return
        fi
    fi
    
    log_info "🐳 Docker イメージクリーンアップ..."
    
    # PyTorchJob Launcher関連のイメージ削除
    IMAGES_TO_REMOVE=$(docker images --format "table {{.Repository}}:{{.Tag}}" | grep -E "(pytorch-job-|optimum-benchmark)" | grep -v REPOSITORY || true)
    
    if [ -n "$IMAGES_TO_REMOVE" ]; then
        echo "削除対象イメージ:"
        echo "$IMAGES_TO_REMOVE" | sed 's/^/  /'
        
        echo "$IMAGES_TO_REMOVE" | while read image; do
            if [ -n "$image" ]; then
                log_info "イメージ削除: $image"
                docker rmi "$image" || true
            fi
        done
    else
        log_info "削除対象のイメージは見つかりませんでした"
    fi
    
    # 未使用イメージのクリーンアップ
    log_info "未使用イメージのクリーンアップ..."
    docker system prune -f || true
    
    log_success "Docker イメージクリーンアップ完了"
}

# メイン実行関数
main() {
    log_info "PyTorch Job Launcher アンインストール開始"
    echo "========================================="
    
    # 事前チェック
    if ! check_kubernetes_connection; then
        log_warn "対象のNamespaceが見つからないため、一部の手順をスキップします"
    fi
    
    # 確認プロンプト
    confirm_uninstall
    
    # アンインストール実行
    echo ""
    log_info "🗑️ アンインストール実行中..."
    
    stop_running_jobs
    remove_application_resources
    remove_configmaps
    remove_rbac
    remove_storage
    remove_training_operator
    remove_namespace
    
    # 確認とクリーンアップ
    verify_cleanup
    show_preserved_files
    
    # Docker イメージクリーンアップ（オプション）
    if command -v docker &> /dev/null; then
        cleanup_docker_images
    fi
    
    log_success "🎉 アンインストール完了！"
}

# 使用方法表示
show_usage() {
    echo "使用方法: $0 [オプション]"
    echo ""
    echo "オプション:"
    echo "  NAMESPACE=<name>              対象Namespace (デフォルト: ml-training)"
    echo "  KEEP_NAMESPACE=<true|false>   Namespace保持 (デフォルト: true)"
    echo "  KEEP_STORAGE=<true|false>     ストレージ保持 (デフォルト: true)"
    echo "  KEEP_TRAINING_OPERATOR=<true|false>  Training Operator保持 (デフォルト: true)"
    echo "  FORCE=<true|false>            確認プロンプトスキップ (デフォルト: false)"
    echo ""
    echo "例:"
    echo "  $0                                    # デフォルト設定"
    echo "  NAMESPACE=my-ml $0                    # カスタムNamespace"
    echo "  KEEP_NAMESPACE=false $0               # Namespaceも削除"
    echo "  KEEP_STORAGE=false $0                 # ストレージも削除"
    echo "  FORCE=true $0                         # 確認なしで実行"
    echo "  KEEP_NAMESPACE=false KEEP_STORAGE=false FORCE=true $0  # 完全削除"
}

# コマンドライン引数処理
if [[ "$1" == "--help" || "$1" == "-h" ]]; then
    show_usage
    exit 0
fi

# スクリプト実行
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
