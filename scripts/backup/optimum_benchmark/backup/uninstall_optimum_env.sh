#!/bin/bash

# Optimum Benchmark環境完全アンインストールスクリプト
# 作成日: 2025年9月5日
# 対象: optimum-benchmark namespace および関連リソース

set -e

echo "=========================================="
echo "Optimum Benchmark環境アンインストール開始"
echo "=========================================="

# 色付きメッセージ用関数
print_info() {
    echo -e "\033[34m[INFO]\033[0m $1"
}

print_success() {
    echo -e "\033[32m[SUCCESS]\033[0m $1"
}

print_warning() {
    echo -e "\033[33m[WARNING]\033[0m $1"
}

print_error() {
    echo -e "\033[31m[ERROR]\033[0m $1"
}

# 確認プロンプト
confirm_deletion() {
    read -p "⚠️  Optimum Benchmark環境を完全に削除しますか？ [y/N]: " confirm
    if [[ ! $confirm =~ ^[Yy]$ ]]; then
        print_info "アンインストールを中止しました"
        exit 0
    fi
}

# データバックアップの確認
backup_confirmation() {
    print_warning "重要: 以下のデータが削除されます："
    echo "  - /workspace内の全てのノートブック"
    echo "  - /datasets内の全てのデータセット" 
    echo "  - /root/.cache/huggingface内のモデルキャッシュ"
    echo "  - ベンチマーク結果"
    echo ""
    read -p "データのバックアップは完了していますか？ [y/N]: " backup_confirm
    if [[ ! $backup_confirm =~ ^[Yy]$ ]]; then
        print_info "必要なデータをバックアップしてから再実行してください"
        exit 0
    fi
}

# 1. 現在の状況確認
check_current_status() {
    print_info "現在の環境状況を確認中..."
    
    if kubectl get namespace optimum-benchmark &>/dev/null; then
        echo ""
        print_info "=== optimum-benchmark namespace 内のリソース ==="
        kubectl get all -n optimum-benchmark 2>/dev/null || true
        
        echo ""
        print_info "=== PersistentVolumeClaim ==="
        kubectl get pvc -n optimum-benchmark 2>/dev/null || true
        
        echo ""
        print_info "=== ConfigMap ==="
        kubectl get configmap -n optimum-benchmark 2>/dev/null || true
        
    else
        print_warning "optimum-benchmark namespace が見つかりません"
    fi
    
    # 旧環境の確認
    if kubectl get namespace ml-experiments &>/dev/null; then
        echo ""
        print_info "=== 旧ml-experiments namespace も確認中 ==="
        kubectl get all -n ml-experiments 2>/dev/null || true
    fi
}

# 2. アクティブな接続の確認と警告
check_active_connections() {
    print_info "アクティブな接続を確認中..."
    
    # Jupyter接続確認
    if kubectl get pods -n optimum-benchmark -l app=optimum-jupyter --no-headers 2>/dev/null | grep -q Running; then
        print_warning "Jupyter Podが実行中です"
        echo "  アクセス中のユーザーがいる可能性があります"
        echo "  URL: http://172.16.100.14:30888"
        echo ""
        read -p "続行しますか？ [y/N]: " continue_confirm
        if [[ ! $continue_confirm =~ ^[Yy]$ ]]; then
            print_info "アンインストールを中止しました"
            exit 0
        fi
    fi
}

# 3. データバックアップの提案
suggest_backup() {
    print_info "データバックアップの方法："
    echo ""
    echo "# ワークスペースのバックアップ"
    echo "kubectl cp optimum-benchmark/\$(kubectl get pods -n optimum-benchmark -l app=optimum-jupyter -o jsonpath='{.items[0].metadata.name}'):/workspace ./workspace-backup"
    echo ""
    echo "# 結果データのバックアップ"
    echo "kubectl cp optimum-benchmark/\$(kubectl get pods -n optimum-benchmark -l app=optimum-jupyter -o jsonpath='{.items[0].metadata.name}'):/workspace/results ./results-backup"
    echo ""
    read -p "今すぐバックアップを実行しますか？ [y/N]: " backup_now
    
    if [[ $backup_now =~ ^[Yy]$ ]]; then
        perform_backup
    fi
}

# 4. バックアップ実行
perform_backup() {
    print_info "バックアップを実行中..."
    
    # バックアップディレクトリ作成
    backup_dir="optimum-benchmark-backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$backup_dir"
    
    # Podが存在する場合のみバックアップ
    if kubectl get pods -n optimum-benchmark -l app=optimum-jupyter --no-headers 2>/dev/null | grep -q Running; then
        pod_name=$(kubectl get pods -n optimum-benchmark -l app=optimum-jupyter -o jsonpath='{.items[0].metadata.name}')
        
        print_info "ワークスペースをバックアップ中..."
        kubectl cp "optimum-benchmark/$pod_name:/workspace" "$backup_dir/workspace" 2>/dev/null || print_warning "ワークスペースのバックアップに失敗"
        
        print_info "結果データをバックアップ中..."
        kubectl cp "optimum-benchmark/$pod_name:/workspace/results" "$backup_dir/results" 2>/dev/null || print_warning "結果データのバックアップに失敗"
        
        print_success "バックアップ完了: $backup_dir"
    else
        print_warning "実行中のPodがないため、バックアップをスキップしました"
    fi
}

# 5. Podとサービスの削除
delete_pods_and_services() {
    print_info "Pod・Service・Deploymentを削除中..."
    
    # Deployment削除
    if kubectl get deployment optimum-jupyter -n optimum-benchmark &>/dev/null; then
        print_info "Deployment optimum-jupyter を削除中..."
        kubectl delete deployment optimum-jupyter -n optimum-benchmark --wait=true
        print_success "Deployment削除完了"
    fi
    
    # Service削除
    if kubectl get service optimum-jupyter-service -n optimum-benchmark &>/dev/null; then
        print_info "Service optimum-jupyter-service を削除中..."
        kubectl delete service optimum-jupyter-service -n optimum-benchmark
        print_success "Service削除完了"
    fi
    
    # 残存Podの強制削除
    remaining_pods=$(kubectl get pods -n optimum-benchmark --no-headers 2>/dev/null | wc -l)
    if [ "$remaining_pods" -gt 0 ]; then
        print_info "残存Podを強制削除中..."
        kubectl delete pods --all -n optimum-benchmark --force --grace-period=0
    fi
}

# 6. PersistentVolumeClaimの削除
delete_pvcs() {
    print_info "PersistentVolumeClaimを削除中..."
    
    pvcs=(
        "optimum-workspace-pvc"
        "optimum-datasets-pvc" 
        "optimum-models-pvc"
    )
    
    for pvc in "${pvcs[@]}"; do
        if kubectl get pvc "$pvc" -n optimum-benchmark &>/dev/null; then
            print_info "PVC $pvc を削除中..."
            kubectl delete pvc "$pvc" -n optimum-benchmark
            print_success "PVC $pvc 削除完了"
        fi
    done
    
    # 関連PVの確認と削除
    print_info "関連PersistentVolumeを確認中..."
    orphaned_pvs=$(kubectl get pv -o jsonpath='{.items[?(@.spec.claimRef.namespace=="optimum-benchmark")].metadata.name}' 2>/dev/null || true)
    
    if [ -n "$orphaned_pvs" ]; then
        for pv in $orphaned_pvs; do
            print_info "PV $pv を削除中..."
            kubectl delete pv "$pv"
        done
    fi
}

# 7. ConfigMapとSecretの削除
delete_configs() {
    print_info "ConfigMapとSecretを削除中..."
    
    # ConfigMap削除
    if kubectl get configmap jupyter-config -n optimum-benchmark &>/dev/null; then
        kubectl delete configmap jupyter-config -n optimum-benchmark
        print_success "ConfigMap削除完了"
    fi
    
    # Secret削除（もしあれば）
    secrets=$(kubectl get secrets -n optimum-benchmark --no-headers 2>/dev/null | grep -v default-token | awk '{print $1}' || true)
    if [ -n "$secrets" ]; then
        for secret in $secrets; do
            kubectl delete secret "$secret" -n optimum-benchmark
        done
        print_success "Secret削除完了"
    fi
}

# 8. Namespaceの削除
delete_namespace() {
    print_info "Namespace optimum-benchmark を削除中..."
    
    if kubectl get namespace optimum-benchmark &>/dev/null; then
        kubectl delete namespace optimum-benchmark
        
        # Namespace削除完了まで待機
        print_info "Namespace削除完了を待機中..."
        while kubectl get namespace optimum-benchmark &>/dev/null; do
            echo -n "."
            sleep 2
        done
        echo ""
        print_success "Namespace削除完了"
    fi
}

# 9. 旧環境の確認と削除
check_and_clean_old_env() {
    print_info "旧環境(ml-experiments)の確認..."
    
    if kubectl get namespace ml-experiments &>/dev/null; then
        # Jupyter関連のみ確認
        jupyter_resources=$(kubectl get all -n ml-experiments -l app=jupyter-gpu --no-headers 2>/dev/null | wc -l)
        
        if [ "$jupyter_resources" -gt 0 ]; then
            print_warning "ml-experiments namespace に旧Jupyter環境が残っています"
            read -p "旧Jupyter環境も削除しますか？ [y/N]: " clean_old
            
            if [[ $clean_old =~ ^[Yy]$ ]]; then
                print_info "旧Jupyter環境を削除中..."
                kubectl delete deployment,service,pvc -n ml-experiments -l app=jupyter-gpu 2>/dev/null || true
                print_success "旧Jupyter環境削除完了"
            fi
        fi
    fi
}

# 10. ローカルファイルの削除
clean_local_files() {
    print_info "ローカル設定ファイルの確認..."
    
    local_files=(
        "optimum-jupyter-deployment.yaml"
        "./optimum-benchmark-backup-*"
    )
    
    for pattern in "${local_files[@]}"; do
        if ls $pattern 1> /dev/null 2>&1; then
            print_warning "ローカルファイルが見つかりました: $pattern"
            read -p "削除しますか？ [y/N]: " delete_local
            if [[ $delete_local =~ ^[Yy]$ ]]; then
                rm -rf $pattern
                print_success "ローカルファイル削除完了: $pattern"
            fi
        fi
    done
}

# 11. 削除後の確認
verify_cleanup() {
    print_info "削除結果を確認中..."
    
    # Namespace確認
    if kubectl get namespace optimum-benchmark &>/dev/null; then
        print_error "Namespace optimum-benchmark がまだ存在します"
    else
        print_success "Namespace optimum-benchmark: 削除済み"
    fi
    
    # PV確認
    remaining_pvs=$(kubectl get pv -o jsonpath='{.items[?(@.spec.claimRef.namespace=="optimum-benchmark")].metadata.name}' 2>/dev/null || true)
    if [ -n "$remaining_pvs" ]; then
        print_warning "関連PVが残っています: $remaining_pvs"
    else
        print_success "関連PV: 削除済み"
    fi
    
    # NodePort確認
    nodeport_services=$(kubectl get svc --all-namespaces -o jsonpath='{range .items[?(@.spec.type=="NodePort")]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.spec.ports[*].nodePort}{"\n"}{end}' | grep -E "(30888|30006)" || true)
    
    if [ -n "$nodeport_services" ]; then
        print_warning "関連NodePortが他のサービスで使用されています:"
        echo "$nodeport_services"
    else
        print_success "NodePort 30888, 30006: 利用可能"
    fi
}

# 12. クリーンアップサマリー
cleanup_summary() {
    print_success "=========================================="
    print_success "Optimum Benchmark環境アンインストール完了"
    print_success "=========================================="
    
    echo ""
    print_info "削除されたリソース:"
    echo "  ✓ Namespace: optimum-benchmark"
    echo "  ✓ Deployment: optimum-jupyter"
    echo "  ✓ Service: optimum-jupyter-service"
    echo "  ✓ PVC: optimum-workspace-pvc, optimum-datasets-pvc, optimum-models-pvc"
    echo "  ✓ ConfigMap: jupyter-config"
    echo "  ✓ 関連PersistentVolume"
    
    echo ""
    print_info "利用可能になったリソース:"
    echo "  ✓ NodePort: 30888 (Jupyter)"
    echo "  ✓ NodePort: 30006 (TensorBoard)"
    echo "  ✓ GPU: dlcsv1, dlcsv2のGPUリソース"
    
    echo ""
    print_info "新しい環境を構築するには:"
    echo "  kubectl apply -f optimum-jupyter-deployment.yaml"
}

# メイン実行フロー
main() {
    # 前提条件チェック
    if ! command -v kubectl &> /dev/null; then
        print_error "kubectlコマンドが見つかりません"
        exit 1
    fi
    
    # Kubernetesクラスタ接続確認
    if ! kubectl cluster-info &>/dev/null; then
        print_error "Kubernetesクラスタに接続できません"
        exit 1
    fi
    
    # 実行フロー
    check_current_status
    echo ""
    confirm_deletion
    backup_confirmation
    check_active_connections
    #suggest_backup
    
    echo ""
    print_info "削除処理を開始します..."
    sleep 2
    
    delete_pods_and_services
    delete_configs
    delete_pvcs
    check_and_clean_old_env
    delete_namespace
    # clean_local_files
    
    echo ""
    verify_cleanup
    cleanup_summary
}

# スクリプト実行
main "$@"