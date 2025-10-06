#!/bin/bash
# Kubernetes部分的クリーンナップスクリプト

echo "🔧 Kubernetes Partial Cleanup Script"
echo "==================================="
echo "Select components to cleanup:"
echo ""

# 選択肢表示
echo "1) Cluster only (keep packages)"
echo "2) Cluster + packages"
echo "3) Network configuration only"
echo "4) Containers and images only"
echo "5) Configuration files only"
echo "6) Full cleanup (equivalent to k8s-cleanup.sh)"
echo ""

read -p "Enter your choice (1-6): " choice

case $choice in
    1)
        echo "🔧 Cleaning up cluster only..."
        # クラスター削除（パッケージ保持）
        ansible-playbook -i inventory/production/hosts.yaml --become --become-user=root ../kubespray/reset.yml
        ;;
    2)
        echo "🔧 Cleaning up cluster and packages..."
        # クラスター削除 + パッケージ削除
        ansible-playbook -i inventory/production/hosts.yaml --become --become-user=root ../kubespray/reset.yml
        # パッケージ削除処理
        ;;
    3)
        echo "🔧 Cleaning up network configuration..."
        # ネットワーク設定のみクリーンアップ
        ;;
    4)
        echo "🔧 Cleaning up containers and images..."
        # コンテナ・イメージのみクリーンアップ
        ;;
    5)
        echo "🔧 Cleaning up configuration files..."
        # 設定ファイルのみクリーンアップ
        ;;
    6)
        echo "🔧 Running full cleanup..."
        ./scripts/k8s-cleanup.sh
        ;;
    *)
        echo "❌ Invalid choice"
        exit 1
        ;;
esac