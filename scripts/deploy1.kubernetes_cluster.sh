#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
KUBESPRAY_DIR="$PROJECT_ROOT/../kubespray"
INVENTORY_PATH="$PROJECT_ROOT/inventory/production"

echo "#########################################################"
echo "# 1. Kubespray クラスター構築 start"
echo "#########################################################"


# Pre-deployment configuration
# Firewall settings
for ip in 172.16.100.14 172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104 172.16.100.105; do
    echo "network setting on $ip..."
    ssh jaist-lab@$ip "
        echo "Configuring firewall settings..."
        # 基本サービス
        sudo ufw allow 22/tcp    comment "SSH"
        sudo ufw allow 1311/tcp  comment "Dell OpenManage"

        # 監視・管理用
        sudo ufw allow 10050/tcp comment "Zabbix Agent"
        sudo ufw allow 9100/tcp  comment "Node Exporter"
        sudo ufw allow 9192/tcp  comment "Kepler Exporter"

        # Web サービス
        sudo ufw allow 80/tcp    comment "HTTP"
        sudo ufw allow 443/tcp   comment "HTTPS"

        # サーバー固有（r760xs1の場合）
        sudo ufw allow 10051/tcp comment "Zabbix Server"
        sudo ufw allow 8080/tcp  comment "Zabbix Web"
        sudo ufw allow 8090/tcp  comment "NetBox"

        # DNS
        sudo ufw allow 53/tcp
        sudo ufw allow 53/udp
        sudo ufw allow out 53/tcp
        sudo ufw allow out 53/udp

        # monitoring
        sudo ufw allow 6443/tcp 
        sudo ufw allow 10250/tcp
        sudo ufw allow 2379:2380/tcp
        sudo ufw allow 30000:32767/tcp
        sudo ufw allow 10251/tcp
        sudo ufw allow 10252/tcp

        # 設定確認
        echo "network status on $ip "
        sudo ufw status numbered
        
    " &
done
wait


cd $KUBESPRAY_DIR
ansible-playbook -i "$INVENTORY_PATH/hosts.yaml" --become --become-user=root ../kubespray/cluster.yml

echo "Kubernetes cluster deployed successfully."


cd $INVENTORY_PATH
sudo cp /etc/kubernetes/admin.conf ~/.kube/config
sudo chown jaist-lab:jaist-lab ~/.kube/config

echo "# 2. 基本診断実行（必須）"
"$SCRIPT_DIR/deploy/cluster-diagnostics.sh"

# echo "# 3. 必要に応じて最小限修復(DNS設定修正)"
# "$SCRIPT_DIR/deploy/dns-config-fix.sh"

echo "# 4. ヘルスチェック"
echo "ヘルスチェックを実行します。"
# node check
kubectl get nodes
kubectl get pods --all-namespaces
"$SCRIPT_DIR/deploy/health-check.sh"

cd $SCRIPT_DIR

# Post-deployment configuration
$SCRIPT_DIR/deploy/getconfig.sh

echo "#########################################################"
echo "# 1. Kubespray クラスター構築 end"
echo "#########################################################"
echo " "
echo "Kubernetes クラスターの構築が完了しました。"
echo " "
echo " "
echo " "
