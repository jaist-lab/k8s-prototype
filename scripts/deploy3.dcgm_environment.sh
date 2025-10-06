#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"


echo "#########################################################"
echo "# 3. GPU環境 構築 start"
echo "#########################################################"

cd $SCRIPT_DIR/DCGM

./step1.check_environment.sh
./step2.GPU_node_prepear.sh
./step3.create_namespace.sh
./step4.install_gpu_operator.sh
./step5.check_after_install.sh

cd $SCRIPT_DIR/
echo "セットアップ完了 DCGM drivers and monitoring environment"


echo "#########################################################"
echo "# 3. GPU環境 構築 end"
echo "#########################################################"
echo " "
echo "GPU環境の構築が完了しました。"
echo " "
echo " "
echo " "