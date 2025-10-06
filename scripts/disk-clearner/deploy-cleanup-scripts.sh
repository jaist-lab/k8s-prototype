#!/bin/bash
# 全ノードに自動クリーンアップスクリプトをデプロイするスクリプト

set -e

SCRIPT_DIR=$(dirname "$0")
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

echo "[$TIMESTAMP] Starting cleanup scripts deployment to all nodes"

# ノード情報取得
MASTER_NODE="172.16.100.14"
GPU_NODES=("172.16.100.31" "172.16.100.32")  # dlcsv1, dlcsv2
CPU_WORKERS=("172.16.100.101" "172.16.100.102" "172.16.100.103" "172.16.100.104" "172.16.100.105")

# SSH設定確認
check_ssh_access() {
    local node_ip=$1
    local node_type=$2
    echo "Checking SSH access to $node_type ($node_ip)..."
    
    if ssh -o ConnectTimeout=5 -o BatchMode=yes jaist-lab@$node_ip "echo 'SSH OK'" > /dev/null 2>&1; then
        echo "  ✓ SSH access OK"
        return 0
    else
        echo "  ✗ SSH access failed"
        return 1
    fi
}

# スクリプトデプロイ関数
deploy_script() {
    local node_ip=$1
    local script_name=$2
    local node_type=$3
    local node_name=$4
    
    echo "Deploying $script_name to $node_type ($node_name - $node_ip)..."
    
    # スクリプトをノードにコピー
    scp "$SCRIPT_DIR/$script_name" jaist-lab@$node_ip:/tmp/
    
    # 実行権限付与とホームディレクトリに移動
    ssh jaist-lab@$node_ip "
        chmod +x /tmp/$script_name
        mv /tmp/$script_name /home/jaist-lab/k8s-cleanup.sh
        echo 'Script deployed to /home/jaist-lab/k8s-cleanup.sh'
    "
    
    echo "  ✓ $script_name deployed successfully"
}

# crontab設定関数
setup_crontab() {
    local node_ip=$1
    local schedule=$2
    local node_type=$3
    
    echo "Setting up crontab on $node_type ($node_ip)..."
    
    ssh jaist-lab@$node_ip "
        # 既存のクリーンアップcronを削除
        crontab -l 2>/dev/null | grep -v 'k8s-cleanup.sh' | crontab - 2>/dev/null || true
        
        # 新しいcronジョブを追加
        (crontab -l 2>/dev/null; echo '$schedule /home/jaist-lab/k8s-cleanup.sh >> /var/log/k8s-cleanup-cron.log 2>&1') | crontab -
        
        echo 'Crontab configured with schedule: $schedule'
        crontab -l | tail -1
    "
    
    echo "  ✓ Crontab configured"
}

# テスト実行関数
test_script() {
    local node_ip=$1
    local node_type=$2
    
    echo "Testing cleanup script on $node_type ($node_ip)..."
    
    ssh jaist-lab@$node_ip "
        echo 'Running test cleanup...'
        /home/jaist-lab/k8s-cleanup.sh
        echo 'Test completed. Check logs:'
        tail -10 /var/log/k8s-*-cleanup.log 2>/dev/null || echo 'Log file not found'
    "
    
    echo "  ✓ Test completed"
}

echo "========================================="
echo "1. Checking SSH access to all nodes..."
echo "========================================="

# SSH接続確認
failed_nodes=()

if ! check_ssh_access "$MASTER_NODE" "Master"; then
    failed_nodes+=("master")
fi

for gpu_node in "${GPU_NODES[@]}"; do
    if ! check_ssh_access "$gpu_node" "GPU Node"; then
        failed_nodes+=("$gpu_node")
    fi
done

for worker_node in "${CPU_WORKERS[@]}"; do
    if ! check_ssh_access "$worker_node" "CPU Worker"; then
        failed_nodes+=("$worker_node")
    fi
done

if [ ${#failed_nodes[@]} -gt 0 ]; then
    echo "❌ SSH access failed to: ${failed_nodes[*]}"
    echo "Please ensure SSH key-based authentication is configured."
    exit 1
fi

echo "========================================="
echo "2. Deploying cleanup scripts..."
echo "========================================="

# Master nodeデプロイ
deploy_script "$MASTER_NODE" "master-cleanup.sh" "Master" "master"

# GPU nodesデプロイ
deploy_script "${GPU_NODES[0]}" "gpu-cleanup.sh" "GPU Node" "dlcsv1"
deploy_script "${GPU_NODES[1]}" "gpu-cleanup.sh" "GPU Node" "dlcsv2"

# CPU worker nodesデプロイ
for i in "${!CPU_WORKERS[@]}"; do
    node_name="node10$((i+1))"
    deploy_script "${CPU_WORKERS[$i]}" "worker-cleanup.sh" "CPU Worker" "$node_name"
done

echo "========================================="
echo "3. Setting up cron schedules..."
echo "========================================="

# 各ノードタイプに応じたスケジュール設定
setup_crontab "$MASTER_NODE" "0 2 * * *" "Master"           # 毎日午前2時
setup_crontab "${GPU_NODES[0]}" "30 2 * * *" "GPU dlcsv1"   # 毎日午前2時30分
setup_crontab "${GPU_NODES[1]}" "0 3 * * *" "GPU dlcsv2"    # 毎日午前3時

# CPU workers（時間差で実行）
for i in "${!CPU_WORKERS[@]}"; do
    minute=$((30 + i * 15))  # 30分、45分、0時、15分
    hour=3
    if [ $minute -ge 60 ]; then
        minute=$((minute - 60))
        hour=4
    fi
    schedule="$minute $hour * * *"
    setup_crontab "${CPU_WORKERS[$i]}" "$schedule" "CPU Worker node10$((i+1))"
done

echo "========================================="
echo "4. Running initial test on each node..."
echo "========================================="

# 各ノードでテスト実行
echo "Testing master node..."
test_script "$MASTER_NODE" "Master"

echo "Testing GPU nodes..."
test_script "${GPU_NODES[0]}" "GPU dlcsv1"
test_script "${GPU_NODES[1]}" "GPU dlcsv2"

echo "Testing CPU worker nodes..."
for i in "${!CPU_WORKERS[@]}"; do
    test_script "${CPU_WORKERS[$i]}" "CPU Worker node10$((i+1))"
done

echo "========================================="
echo "5. Deployment Summary"
echo "========================================="

cat << 'EOF'
✅ Cleanup scripts deployed successfully to all nodes:

Master Node (172.16.100.14):
  - Script: /home/jaist-lab/k8s-cleanup.sh (master-cleanup.sh)
  - Schedule: Daily 2:00 AM
  - Features: Control plane logs, etcd, API server cleanup

GPU Nodes:
  - dlcsv1 (172.16.100.31): Daily 2:30 AM
  - dlcsv2 (172.16.100.32): Daily 3:00 AM  
  - Features: NVIDIA logs, ML temp files, CUDA cache cleanup

CPU Worker Nodes:
  - node101 (172.16.100.101): Daily 3:30 AM
  - node102 (172.16.100.102): Daily 3:45 AM
  - node103 (172.16.100.103): Daily 4:00 AM
  - node104 (172.16.100.104): Daily 4:15 AM
  - Features: Monitoring logs, ArgoCD, cert-manager cleanup

Log Monitoring:
  - Each node: /var/log/k8s-*-cleanup.log
  - Cron logs: /var/log/k8s-cleanup-cron.log

Manual Execution:
  - Run on any node: /home/jaist-lab/k8s-cleanup.sh
EOF

echo ""
echo "📋 Next Steps:"
echo "1. Monitor logs over the next few days"
echo "2. Adjust retention periods if needed"  
echo "3. Deploy cAdvisor after master DiskPressure is resolved"
echo ""
echo "[$TIMESTAMP] Deployment completed successfully!"
