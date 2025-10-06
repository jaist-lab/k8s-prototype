#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"

echo "#########################################################"
echo "# 5.Argo CD 構築 start"
echo "#########################################################"

cd $SCRIPT_DIR/argocd

./step1.pre_check_env.sh
./step2.install_argocd.sh
echo ""
echo "=== ArgoCD インストール完了 ==="

./step3.setup_argocd.sh

echo "セットアップ完了”
echo "Argo CD の初期パスワードは admin です。"
echo "初回ログイン後、パスワードの変更を強くお勧めします。"

   
echo "以下のスクリプトで動作確認を行います。"
echo "1. argocd/step4.check_after_install.sh: Argo CD の動作確認"
echo "2. argocd/step5.make_sample_application.sh: サンプルアプリケーションの作成とデプロイ"
echo "順番に実行してください。"


echo "#########################################################"
echo "# 5. Argo CD  構築 end"
echo "#########################################################"
echo " "
echo "Argo CD 環境の構築が完了しました。"
echo " "
echo " "
echo " "