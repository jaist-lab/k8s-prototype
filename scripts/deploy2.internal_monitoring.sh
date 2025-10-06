#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"

echo "#########################################################"
echo "# 2. Internal  Prometheus/Grafana 構築 start"
echo "#########################################################"

cd $SCRIPT_DIR/internal_monitoring

./step1.check_environment.sh
./step2.create_namespace.sh
./step3.patch_kube_proxy_metricsBindAddress.sh
./step4.internal_monitoring_setup.sh
./step5.check_after_install.sh

cd $SCRIPT_DIR/
echo "セットアップ完了 internal_monitoring"

echo "#########################################################"
echo "# 2. Internal  Prometheus/Grafana 構築 end"
echo "#########################################################"
echo " "
echo "monitoring環境の構築が完了しました。"
echo " "
echo " "
echo " "