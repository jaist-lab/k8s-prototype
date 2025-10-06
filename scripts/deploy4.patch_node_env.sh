#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"

echo "#########################################################"
echo "# 4. Node taint  構築 start"
echo "#########################################################"

cd $SCRIPT_DIR/patch_node_env

./step1.check_environment.sh
./step2.setup_taint_gpu_node.sh
./step3.move_pods_from_gpu_nodes.sh
./step4.post_check_environment.sh

echo "#########################################################"
echo "# 4. Node taint  構築 end"
echo "#########################################################"
echo " "
echo "monitoring環境の構築が完了しました。"
echo " "
echo " "
echo " "