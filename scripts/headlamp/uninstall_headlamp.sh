#!/bin/bash

# Headlamp アンインストールスクリプト
# 使用方法: ./uninstall_headlamp.sh [OPTIONS]

set -e

# デフォルト値
RELEASE_NAME="my-headlamp"
NAMESPACE="kube-system"
REMOVE_NAMESPACE="false"
REMOVE_REPO="false"
FORCE="false"
DRY_RUN="false"
VERBOSE="false"

# 色付きログ用の設定
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ログ関数
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# ヘルプ表示
show_help() {
    cat << EOF
Headlamp アンインストールスクリプト

使用方法:
    $0 [OPTIONS]

オプション:
    -n, --name RELEASE_NAME     Helmリリース名 (デフォルト: my-headlamp)
    --namespace NAMESPACE       ネームスペース (デフォルト: kube-system)
    --remove-namespace          ネームスペースも削除 (kube-systemは除く)
    --remove-repo              Helmリポジトリも削除
    --force                    確認なしで強制実行
    --dry-run                  実際の削除を行わずに確認のみ
    -v, --verbose              詳細な出力を表示
    -h, --help                 このヘルプを表示

例:
    $0                                          # デフォルト設定でアンインストール
    $0 -n headlamp --namespace headlamp-ns      # カスタム名前とネームスペース
    $0 --remove-namespace                       # ネームスペースも削除
    $0 --remove-repo                           # Helmリポジトリも削除
    $0 --force                                 # 確認なしで実行
    $0 --dry-run                               # ドライラン実行
EOF
}

# 引数解析
while [[ $# -gt 0 ]]; do
    case $1 in
        -n|--name)
            RELEASE_NAME="$2"
            shift 2
            ;;
        --namespace)
            NAMESPACE="$2"
            shift 2
            ;;
        --remove-namespace)
            REMOVE_NAMESPACE="true"
            shift
            ;;
        --remove-repo)
            REMOVE_REPO="true"
            shift
            ;;
        --force)
            FORCE="true"
            shift
            ;;
        --dry-run)
            DRY_RUN="true"
            shift
            ;;
        -v|--verbose)
            VERBOSE="true"
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            log_error "不明なオプション: $1"
            show_help
            exit 1
            ;;
    esac
done

# 前提条件チェック
check_prerequisites() {
    log_info "前提条件をチェックしています..."
    
    # kubectl コマンドの確認
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl が見つかりません。"
        exit 1
    fi
    
    # helm コマンドの確認
    if ! command -v helm &> /dev/null; then
        log_error "helm が見つかりません。"
        exit 1
    fi
    
    # Kubernetesクラスターへの接続確認
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Kubernetesクラスターに接続できません。"
        exit 1
    fi
    
    log_success "前提条件チェック完了"
}

# インストール状況の確認
check_installation() {
    log_info "インストール状況をチェックしています..."
    
    # Helmリリースの確認
    if ! helm list -n "$NAMESPACE" | grep -q "^$RELEASE_NAME"; then
        log_error "リリース '$RELEASE_NAME' がネームスペース '$NAMESPACE' に見つかりません。"
        log_info "利用可能なリリース一覧:"
        helm list -n "$NAMESPACE"
        exit 1
    fi
    
    log_success "リリース '$RELEASE_NAME' が見つかりました。"
}

# 現在の状態表示
show_current_state() {
    log_info "現在の状態:"
    
    # Helmリリース情報
    log_info "Helmリリース:"
    helm list -n "$NAMESPACE" | grep "$RELEASE_NAME"
    
    # Pod情報
    log_info "Pod一覧:"
    kubectl get pods -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp || true
    
    # サービス情報
    log_info "サービス一覧:"
    kubectl get svc -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp || true
    
    # Ingress情報（存在する場合）
    if kubectl get ingress -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp &> /dev/null; then
        log_info "Ingress一覧:"
        kubectl get ingress -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp
    fi
}

# 確認プロンプト
confirm_removal() {
    if [[ "$FORCE" == "true" || "$DRY_RUN" == "true" ]]; then
        return
    fi
    
    echo
    log_warning "以下の操作を実行します:"
    echo "  - Helmリリース '$RELEASE_NAME' をネームスペース '$NAMESPACE' から削除"
    
    if [[ "$REMOVE_NAMESPACE" == "true" && "$NAMESPACE" != "kube-system" ]]; then
        echo "  - ネームスペース '$NAMESPACE' を削除"
    fi
    
    if [[ "$REMOVE_REPO" == "true" ]]; then
        echo "  - Helmリポジトリ 'headlamp' を削除"
    fi
    
    echo
    read -p "続行しますか？ (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "アンインストールを中止しました。"
        exit 0
    fi
}

# Helmリリースの削除
uninstall_helm_release() {
    log_info "Helmリリース '$RELEASE_NAME' を削除しています..."
    
    local cmd="helm uninstall $RELEASE_NAME --namespace $NAMESPACE"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_info "[DRY-RUN] 実行予定コマンド: $cmd"
        return
    fi
    
    if [[ "$VERBOSE" == "true" ]]; then
        eval "$cmd"
    else
        eval "$cmd" > /dev/null
    fi
    
    log_success "Helmリリースの削除が完了しました。"
}

# ネームスペースの削除
remove_namespace() {
    if [[ "$REMOVE_NAMESPACE" != "true" ]]; then
        return
    fi
    
    if [[ "$NAMESPACE" == "kube-system" ]]; then
        log_warning "kube-systemネームスペースは削除できません。スキップします。"
        return
    fi
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_info "[DRY-RUN] ネームスペース '$NAMESPACE' を削除します。"
        return
    fi
    
    log_info "ネームスペース '$NAMESPACE' を削除しています..."
    
    # ネームスペース内に他のリソースがないか確認
    local resource_count=$(kubectl get all -n "$NAMESPACE" --no-headers 2>/dev/null | wc -l)
    if [[ $resource_count -gt 0 ]]; then
        log_warning "ネームスペース '$NAMESPACE' に他のリソースが存在します。"
        kubectl get all -n "$NAMESPACE"
        read -p "それでも削除しますか？ (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "ネームスペースの削除をスキップしました。"
            return
        fi
    fi
    
    kubectl delete namespace "$NAMESPACE"
    log_success "ネームスペースの削除が完了しました。"
}

# Helmリポジトリの削除
remove_helm_repo() {
    if [[ "$REMOVE_REPO" != "true" ]]; then
        return
    fi
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_info "[DRY-RUN] Helmリポジトリ 'headlamp' を削除します。"
        return
    fi
    
    log_info "Helmリポジトリ 'headlamp' を削除しています..."
    
    if helm repo list | grep -q "headlamp"; then
        helm repo remove headlamp
        log_success "Helmリポジトリの削除が完了しました。"
    else
        log_info "Helmリポジトリ 'headlamp' は既に削除されているか、存在しません。"
    fi
}

# 削除後の確認
verify_removal() {
    if [[ "$DRY_RUN" == "true" ]]; then
        return
    fi
    
    log_info "削除状況を確認しています..."
    
    # Helmリリースの確認
    if helm list -n "$NAMESPACE" | grep -q "^$RELEASE_NAME" 2>/dev/null; then
        log_error "Helmリリースがまだ存在しています。"
    else
        log_success "Helmリリースが正常に削除されました。"
    fi
    
    # Podの確認
    local remaining_pods=$(kubectl get pods -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp --no-headers 2>/dev/null | wc -l)
    if [[ $remaining_pods -gt 0 ]]; then
        log_warning "まだ $remaining_pods 個のPodが残っています。削除処理中の可能性があります。"
        kubectl get pods -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp
    else
        log_success "すべてのPodが削除されました。"
    fi
    
    # ネームスペースの確認（削除指定時）
    if [[ "$REMOVE_NAMESPACE" == "true" && "$NAMESPACE" != "kube-system" ]]; then
        if kubectl get namespace "$NAMESPACE" &> /dev/null; then
            log_warning "ネームスペース '$NAMESPACE' がまだ存在します。削除処理中の可能性があります。"
        else
            log_success "ネームスペースが削除されました。"
        fi
    fi
}

# クリーンアップのヒント表示
show_cleanup_tips() {
    if [[ "$DRY_RUN" == "true" ]]; then
        return
    fi
    
    echo
    log_info "クリーンアップのヒント:"
    
    if [[ "$REMOVE_NAMESPACE" != "true" && "$NAMESPACE" != "kube-system" ]]; then
        echo "  ネームスペースを削除する場合:"
        echo "    kubectl delete namespace $NAMESPACE"
    fi
    
    if [[ "$REMOVE_REPO" != "true" ]]; then
        echo "  Helmリポジトリを削除する場合:"
        echo "    helm repo remove headlamp"
    fi
    
    echo "  PersistentVolumeClaimが残っている場合の確認:"
    echo "    kubectl get pvc -n $NAMESPACE"
    
    echo "  ConfigMapやSecretが残っている場合の確認:"
    echo "    kubectl get configmap,secret -n $NAMESPACE -l app.kubernetes.io/name=headlamp"
}

# メイン処理
main() {
    log_info "Headlamp アンインストールスクリプトを開始します..."
    log_info "リリース名: $RELEASE_NAME"
    log_info "ネームスペース: $NAMESPACE"
    
    check_prerequisites
    check_installation
    show_current_state
    confirm_removal
    uninstall_helm_release
    remove_namespace
    remove_helm_repo
    verify_removal
    show_cleanup_tips
    
    log_success "アンインストール処理が完了しました！"
}

# スクリプト実行
main "$@"
