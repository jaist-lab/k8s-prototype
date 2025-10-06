#!/bin/bash

# Headlamp インストールスクリプト
# 使用方法: ./install_headlamp.sh [OPTIONS]

set -e

# デフォルト値
RELEASE_NAME="my-headlamp"
NAMESPACE="kube-system"
CHART_VERSION=""
SERVICE_TYPE="NodePort"
REPLICA_COUNT="1"
ENABLE_INGRESS="false"
INGRESS_HOST=""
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
Headlamp インストールスクリプト

使用方法:
    $0 [OPTIONS]

オプション:
    -n, --name RELEASE_NAME     Helmリリース名 (デフォルト: my-headlamp)
    --namespace NAMESPACE       インストール先ネームスペース (デフォルト: kube-system)
    --chart-version VERSION     Helmチャートのバージョン指定
    --service-type TYPE         サービスタイプ (ClusterIP/NodePort/LoadBalancer) (デフォルト: ClusterIP)
    --replicas COUNT           レプリカ数 (デフォルト: 1)
    --enable-ingress           Ingressを有効化
    --ingress-host HOST        Ingressのホスト名 (--enable-ingressと併用)
    --dry-run                  実際のインストールを行わずに確認のみ
    -v, --verbose              詳細な出力を表示
    -h, --help                 このヘルプを表示

例:
    $0                                          # デフォルト設定でインストール
    $0 -n headlamp --namespace headlamp-ns      # カスタム名前とネームスペース
    $0 --service-type LoadBalancer              # LoadBalancerサービスでインストール
    $0 --enable-ingress --ingress-host headlamp.example.com  # Ingress有効化
    $0 --dry-run                                # ドライラン実行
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
        --chart-version)
            CHART_VERSION="$2"
            shift 2
            ;;
        --service-type)
            SERVICE_TYPE="$2"
            shift 2
            ;;
        --replicas)
            REPLICA_COUNT="$2"
            shift 2
            ;;
        --enable-ingress)
            ENABLE_INGRESS="true"
            shift
            ;;
        --ingress-host)
            INGRESS_HOST="$2"
            shift 2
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
        log_error "kubectl が見つかりません。kubectlをインストールしてください。"
        exit 1
    fi
    
    # helm コマンドの確認
    if ! command -v helm &> /dev/null; then
        log_error "helm が見つかりません。Helmをインストールしてください。"
        exit 1
    fi
    
    # Kubernetesクラスターへの接続確認
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Kubernetesクラスターに接続できません。kubeconfigを確認してください。"
        exit 1
    fi
    
    log_success "前提条件チェック完了"
}

# 既存インストールの確認
check_existing_installation() {
    log_info "既存のインストールをチェックしています..."
    
    if helm list -n "$NAMESPACE" | grep -q "^$RELEASE_NAME"; then
        log_warning "リリース '$RELEASE_NAME' は既にネームスペース '$NAMESPACE' にインストールされています。"
        read -p "アップグレードしますか？ (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "インストールを中止しました。"
            exit 0
        fi
        UPGRADE_MODE="true"
    else
        UPGRADE_MODE="false"
    fi
}

# Helmリポジトリの設定
setup_helm_repo() {
    log_info "Helmリポジトリを設定しています..."
    
    # リポジトリの追加
    if helm repo list | grep -q "headlamp"; then
        log_info "headlampリポジトリは既に追加されています。"
    else
        helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
        log_success "headlampリポジトリを追加しました。"
    fi
    
    # リポジトリの更新
    helm repo update
    log_success "Helmリポジトリを更新しました。"
}

# ネームスペースの作成
create_namespace() {
    if [[ "$NAMESPACE" != "kube-system" ]]; then
        if ! kubectl get namespace "$NAMESPACE" &> /dev/null; then
            log_info "ネームスペース '$NAMESPACE' を作成しています..."
            if [[ "$DRY_RUN" == "false" ]]; then
                kubectl create namespace "$NAMESPACE"
                log_success "ネームスペース '$NAMESPACE' を作成しました。"
            else
                log_info "[DRY-RUN] ネームスペース '$NAMESPACE' を作成します。"
            fi
        else
            log_info "ネームスペース '$NAMESPACE' は既に存在します。"
        fi
    fi
}

# Helmコマンドの構築
build_helm_command() {
    local cmd
    
    if [[ "$UPGRADE_MODE" == "true" ]]; then
        cmd="helm upgrade"
    else
        cmd="helm install"
    fi
    
    cmd="$cmd $RELEASE_NAME headlamp/headlamp"
    cmd="$cmd --namespace $NAMESPACE"
    
    if [[ "$UPGRADE_MODE" == "false" ]]; then
        cmd="$cmd --create-namespace"
    fi
    
    if [[ -n "$CHART_VERSION" ]]; then
        cmd="$cmd --version $CHART_VERSION"
    fi
    
    # 設定値の追加
    cmd="$cmd --set replicaCount=$REPLICA_COUNT"
    cmd="$cmd --set service.type=$SERVICE_TYPE"
    
    if [[ "$ENABLE_INGRESS" == "true" ]]; then
        cmd="$cmd --set ingress.enabled=true"
        if [[ -n "$INGRESS_HOST" ]]; then
            cmd="$cmd --set ingress.hosts[0].host=$INGRESS_HOST"
        fi
    fi
    
    if [[ "$DRY_RUN" == "true" ]]; then
        cmd="$cmd --dry-run"
    fi
    
    echo "$cmd"
}

# Headlampのインストール/アップグレード
install_headlamp() {
    local helm_cmd=$(build_helm_command)
    
    log_info "Headlampをインストール/アップグレードしています..."
    log_info "実行コマンド: $helm_cmd"
    
    if [[ "$VERBOSE" == "true" || "$DRY_RUN" == "true" ]]; then
        eval "$helm_cmd"
    else
        eval "$helm_cmd" > /dev/null
    fi
    
    if [[ "$DRY_RUN" == "false" ]]; then
        if [[ "$UPGRADE_MODE" == "true" ]]; then
            log_success "Headlampのアップグレードが完了しました。"
        else
            log_success "Headlampのインストールが完了しました。"
        fi
    else
        log_info "ドライラン完了。実際のインストールは行われませんでした。"
    fi
}

# インストール状況の確認
verify_installation() {
    if [[ "$DRY_RUN" == "true" ]]; then
        return
    fi
    
    log_info "インストール状況を確認しています..."
    
    # Podの状態確認
    log_info "Podの状態:"
    kubectl get pods -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp
    
    # サービスの確認
    log_info "サービスの状態:"
    kubectl get svc -n "$NAMESPACE" -l app.kubernetes.io/name=headlamp
    
    # Helmリリースの確認
    log_info "Helmリリースの状態:"
    helm list -n "$NAMESPACE" | grep "$RELEASE_NAME"
}

# アクセス情報の表示
show_access_info() {
    if [[ "$DRY_RUN" == "true" ]]; then
        return
    fi
    
    log_info "アクセス情報:"
    
    case "$SERVICE_TYPE" in
        "ClusterIP")
            echo "ポートフォワードでアクセスしてください:"
            echo "  kubectl port-forward -n $NAMESPACE svc/$RELEASE_NAME 8080:80"
            echo "  その後、ブラウザで http://localhost:8080 にアクセス"
            ;;
        "NodePort")
            echo "NodePortでアクセスできます:"
            local nodeport=$(kubectl get svc -n "$NAMESPACE" "$RELEASE_NAME" -o jsonpath='{.spec.ports[0].nodePort}')
            echo "  http://<Node-IP>:$nodeport"
            ;;
        "LoadBalancer")
            echo "LoadBalancerのIPアドレスを確認してください:"
            echo "  kubectl get svc -n $NAMESPACE $RELEASE_NAME"
            ;;
    esac
    
    if [[ "$ENABLE_INGRESS" == "true" && -n "$INGRESS_HOST" ]]; then
        echo "Ingressでアクセス可能:"
        echo "  http://$INGRESS_HOST"
    fi
}

# メイン処理
main() {
    log_info "Headlamp インストールスクリプトを開始します..."
    log_info "リリース名: $RELEASE_NAME"
    log_info "ネームスペース: $NAMESPACE"
    log_info "サービスタイプ: $SERVICE_TYPE"
    log_info "レプリカ数: $REPLICA_COUNT"
    
    check_prerequisites
    check_existing_installation
    setup_helm_repo
    create_namespace
    install_headlamp
    verify_installation
    show_access_info
    
    log_success "処理が完了しました！"
}

# スクリプト実行
main "$@"
