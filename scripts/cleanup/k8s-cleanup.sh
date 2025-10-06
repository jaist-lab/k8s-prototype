#!/bin/bash
# 修正版 Kubernetes環境完全クリーンナップスクリプト
# SSH等の基本管理機能は維持

set -e

echo "🧹 Kubernetes Cluster Cleanup Script (Fixed)"
echo "============================================="
echo "⚠️  This will completely remove Kubernetes cluster"
echo "✅ SSH and basic remote management will be preserved"
echo ""

# 確認プロンプト
read -p "🔴 Are you sure you want to cleanup the entire cluster? (yes/no): " confirm
if [ "$confirm" != "yes" ]; then
    echo "❌ Cleanup cancelled"
    exit 0
fi

echo ""
echo "🚀 Starting Kubernetes cluster cleanup..."

# 変数設定
MASTER_IP="172.16.100.14"
WORKER_IPS="172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104"
ALL_IPS="$MASTER_IP $WORKER_IPS"

# ログディレクトリ作成
LOG_DIR="/tmp/k8s-cleanup-$(date +%Y%m%d-%H%M%S)"
mkdir -p $LOG_DIR
echo "📝 Logs will be saved to: $LOG_DIR"

# ログ関数
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a $LOG_DIR/cleanup.log
}

log "🧹 Kubernetes cluster cleanup started"

# 1. Kubesprayリセット（修正版 - スキップ）
echo ""
echo "🔧 Step 1: Skipping Kubespray reset (using manual cleanup)..."
log "Skipping Kubespray reset due to version compatibility issues"

# 代わりに手動での段階的停止を実行
echo "🔧 Step 1a: Manual Kubernetes service shutdown..."

# 手動リセット関数
manual_k8s_reset() {
    local node_ip=$1
    local node_type=$2
    
    log "Manual Kubernetes reset on $node_ip ($node_type)"
    
    ssh jaist-lab@$node_ip "
        echo '🛑 Manual Kubernetes shutdown on $node_ip ($node_type)...'
        
        # 1. Kubernetesサービス停止
        echo '  - Stopping kubelet...'
        sudo systemctl stop kubelet 2>/dev/null || true
        sudo systemctl disable kubelet 2>/dev/null || true
        
        # 2. マスターノード専用処理
        if [ '$node_type' = 'master' ]; then
            echo '  - Stopping master components...'
            sudo systemctl stop etcd 2>/dev/null || true
            sudo systemctl disable etcd 2>/dev/null || true
            
            # Static pod プロセス強制停止
            sudo pkill -f kube-apiserver 2>/dev/null || true
            sudo pkill -f kube-controller-manager 2>/dev/null || true
            sudo pkill -f kube-scheduler 2>/dev/null || true
            
            # etcd プロセス停止
            sudo pkill -f etcd 2>/dev/null || true
        fi
        
        # 3. コンテナランタイム停止
        echo '  - Stopping container runtimes...'
        sudo systemctl stop containerd 2>/dev/null || true
        sudo systemctl stop docker 2>/dev/null || true
        
        # 4. CNI関連プロセス停止
        echo '  - Stopping CNI processes...'
        sudo pkill -f calico 2>/dev/null || true
        sudo pkill -f flannel 2>/dev/null || true
        sudo pkill -f weave 2>/dev/null || true
        
        # 5. kube-proxy停止
        echo '  - Stopping kube-proxy...'
        sudo pkill -f kube-proxy 2>/dev/null || true
        
        # 6. 残留プロセス確認と停止
        echo '  - Cleaning up remaining processes...'
        sudo pkill -f kubelet 2>/dev/null || true
        sudo pkill -f containerd-shim 2>/dev/null || true
        sudo pkill -f runc 2>/dev/null || true
        
        # 7. マウント解除
        echo '  - Unmounting Kubernetes volumes...'
        # kubeletマウントポイント解除
        for mount in \$(mount | grep '/var/lib/kubelet' | awk '{print \$3}' | sort -r); do
            sudo umount \"\$mount\" 2>/dev/null || true
        done
        
        # tmpfsマウント解除
        for mount in \$(mount | grep 'tmpfs.*kube' | awk '{print \$3}'); do
            sudo umount \"\$mount\" 2>/dev/null || true
        done
        
        echo '✅ Manual Kubernetes shutdown completed on $node_ip'
    " || log "⚠️ Failed to reset services on $node_ip"
}

# マスターノードリセット
echo "  �� Resetting master node..."
manual_k8s_reset "$MASTER_IP" "master"

# ワーカーノードリセット
echo "  🎯 Resetting worker nodes..."
for worker_ip in $WORKER_IPS; do
    manual_k8s_reset "$worker_ip" "worker"
done

# 2. コンテナ・イメージクリーンアップ（改良版）
echo ""
echo "🔧 Step 2: Cleaning up containers and images..."
for node_ip in $ALL_IPS; do
    log "Cleaning containers and images on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'Container cleanup on $node_ip...'
        
        # containerdが動作中の場合のみクリーンアップ
        if systemctl is-active --quiet containerd 2>/dev/null; then
            echo '  containerd is running, cleaning up containers...'
            # crictl利用可能性確認
            if command -v crictl >/dev/null 2>&1; then
                # 実行中コンテナ停止
                running_containers=\$(sudo crictl ps -q 2>/dev/null || true)
                if [ -n \"\$running_containers\" ]; then
                    echo \"  Stopping \$(echo \$running_containers | wc -w) running containers...\"
                    echo \$running_containers | xargs -r sudo crictl stop 2>/dev/null || true
                fi
                
                # 全コンテナ削除
                all_containers=\$(sudo crictl ps -aq 2>/dev/null || true)
                if [ -n \"\$all_containers\" ]; then
                    echo \"  Removing \$(echo \$all_containers | wc -w) containers...\"
                    echo \$all_containers | xargs -r sudo crictl rm 2>/dev/null || true
                fi
                
                # 全イメージ削除
                all_images=\$(sudo crictl images -q 2>/dev/null || true)
                if [ -n \"\$all_images\" ]; then
                    echo \"  Removing \$(echo \$all_images | wc -w) images...\"
                    echo \$all_images | xargs -r sudo crictl rmi 2>/dev/null || true
                fi
            fi
        fi
        
        # dockerが利用可能な場合のみクリーンアップ
        if command -v docker >/dev/null 2>&1 && systemctl is-active --quiet docker 2>/dev/null; then
            echo '  docker is available, cleaning up...'
            # Docker コンテナ・イメージクリーンアップ
            sudo docker stop \$(sudo docker ps -aq) 2>/dev/null || true
            sudo docker rm \$(sudo docker ps -aq) 2>/dev/null || true
            sudo docker rmi \$(sudo docker images -q) 2>/dev/null || true
        fi
        
        # サービス完全停止
        sudo systemctl stop containerd 2>/dev/null || true
        sudo systemctl stop docker 2>/dev/null || true
        sleep 3
        
        # プロセス強制終了
        sudo pkill -f containerd-shim 2>/dev/null || true
        sudo pkill -f runc 2>/dev/null || true
        sudo pkill -f dockerd 2>/dev/null || true
        
        # データディレクトリクリア
        echo '  Cleaning data directories...'
        sudo rm -rf /var/lib/containerd/* 2>/dev/null || true
        sudo rm -rf /var/lib/docker/* 2>/dev/null || true
        sudo rm -rf /var/lib/dockershim/* 2>/dev/null || true
        sudo rm -rf /run/containerd/* 2>/dev/null || true
        sudo rm -rf /run/runc/* 2>/dev/null || true
        
        echo '✅ Container cleanup completed on $node_ip'
    " || log "⚠️ Failed to cleanup containers on $node_ip (may be already clean)"
done

# 3. Kubernetesファイル・ディレクトリ削除
echo ""
echo "🔧 Step 3: Removing Kubernetes files and directories..."
for node_ip in $ALL_IPS; do
    log "Removing Kubernetes files on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'File cleanup on $node_ip...'
        
        # Kubernetes設定ディレクトリ
        echo '  - Removing Kubernetes configs...'
        sudo rm -rf /etc/kubernetes/ 2>/dev/null || true
        sudo rm -rf /var/lib/kubelet/ 2>/dev/null || true
        sudo rm -rf /var/lib/etcd/ 2>/dev/null || true
        sudo rm -rf ~/.kube/ 2>/dev/null || true
        sudo rm -rf /root/.kube/ 2>/dev/null || true
        
        # CNI設定
        echo '  - Removing CNI configs...'
        sudo rm -rf /etc/cni/ 2>/dev/null || true
        sudo rm -rf /opt/cni/ 2>/dev/null || true
        sudo rm -rf /var/lib/cni/ 2>/dev/null || true
        
        # 証明書
        echo '  - Removing certificates...'
        sudo rm -rf /etc/ssl/etcd/ 2>/dev/null || true
        sudo rm -rf /etc/pki/etcd/ 2>/dev/null || true
        
        # ログファイル
        echo '  - Removing log files...'
        sudo rm -rf /var/log/kubernetes/ 2>/dev/null || true
        sudo rm -rf /var/log/calico/ 2>/dev/null || true
        sudo rm -rf /var/log/pods/ 2>/dev/null || true
        
        # 一時ファイル
        echo '  - Removing temporary files...'
        sudo rm -rf /tmp/k8s-* 2>/dev/null || true
        sudo rm -rf /tmp/kubeadm-* 2>/dev/null || true
        
        echo '✅ File cleanup completed on $node_ip'
    " || log "⚠️ Failed to remove some files on $node_ip"
done

# 4. ネットワーク設定クリーンアップ
echo ""
echo "�� Step 4: Cleaning up network configuration..."
for node_ip in $ALL_IPS; do
    log "Cleaning network configuration on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'Network cleanup on $node_ip...'
        
        # Calicoネットワークインターフェース削除
        echo '  - Removing Calico interfaces...'
        sudo ip link delete vxlan.calico 2>/dev/null || true
        sudo ip link delete kube-ipvs0 2>/dev/null || true
        
        # Calicoインターフェース削除（動的生成されたもの）
        echo '  - Removing dynamic Calico interfaces...'
        for iface in \$(ip link show | grep 'cali' | awk -F': ' '{print \$2}' | cut -d'@' -f1 2>/dev/null); do
            sudo ip link delete \$iface 2>/dev/null || true
        done
        
        # Flannelインターフェース削除
        sudo ip link delete flannel.1 2>/dev/null || true
        sudo ip link delete cni0 2>/dev/null || true
        
        # iptablesルール削除（Kubernetesチェーンのみ）
        ## echo '  - Cleaning iptables rules...'
        ## # NAT table cleanup
        ## sudo iptables -t nat -F KUBE-SERVICES 2>/dev/null || true
        ## sudo iptables -t nat -X KUBE-SERVICES 2>/dev/null || true
        ## sudo iptables -t nat -F KUBE-NODEPORTS 2>/dev/null || true
        ## sudo iptables -t nat -X KUBE-NODEPORTS 2>/dev/null || true
        ## sudo iptables -t nat -F KUBE-POSTROUTING 2>/dev/null || true
        ## sudo iptables -t nat -X KUBE-POSTROUTING 2>/dev/null || true
        
        # Filter table cleanup
        ## sudo iptables -t filter -F KUBE-FORWARD 2>/dev/null || true
        ## sudo iptables -t filter -X KUBE-FORWARD 2>/dev/null || true
        ## sudo iptables -t filter -F KUBE-SERVICES 2>/dev/null || true
        ## sudo iptables -t filter -X KUBE-SERVICES 2>/dev/null || true
        
        # ip6tables cleanup
        ## sudo ip6tables -t nat -F KUBE-SERVICES 2>/dev/null || true
        ## sudo ip6tables -t nat -X KUBE-SERVICES 2>/dev/null || true
        ## sudo ip6tables -t filter -F KUBE-FORWARD 2>/dev/null || true
        ## sudo ip6tables -t filter -X KUBE-FORWARD 2>/dev/null || true
        
        # ipvsルール削除
        ## echo '  - Cleaning IPVS rules...'
        ## sudo ipvsadm -C 2>/dev/null || true
        
        echo '✅ Network cleanup completed on $node_ip'
    " || log "⚠️ Failed to cleanup network on $node_ip"
done

# 5. systemd-resolved設定復元
echo ""
echo "🔧 Step 5: Restoring systemd-resolved configuration..."
for node_ip in $ALL_IPS; do
    log "Restoring systemd-resolved on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'systemd-resolved restoration on $node_ip...'
        
        # バックアップから復元（利用可能な場合）
        if ls /etc/systemd/resolved.conf.backup* 1> /dev/null 2>&1; then
            latest_backup=\$(ls -t /etc/systemd/resolved.conf.backup* | head -1)
            echo \"  Restoring from backup: \$latest_backup\"
            sudo cp \"\$latest_backup\" /etc/systemd/resolved.conf
        else
            # デフォルト設定に復元
            echo '  Restoring default systemd-resolved configuration...'
            sudo tee /etc/systemd/resolved.conf > /dev/null << 'RESOLVED_EOF'
[Resolve]
#DNS=
#FallbackDNS=
#Domains=
#DNSSEC=no
#DNSOverTLS=no
#MulticastDNS=no
#LLMNR=no
#Cache=yes
#DNSStubListener=yes
RESOLVED_EOF
        fi
        
        echo '  Restarting systemd-resolved...'
        sudo systemctl restart systemd-resolved
        
        echo '✅ systemd-resolved restoration completed on $node_ip'
    " || log "⚠️ Failed to restore systemd-resolved on $node_ip"
done

# 6. カーネルモジュール設定復元
echo ""
echo "🔧 Step 6: Restoring kernel module configuration..."
for node_ip in $ALL_IPS; do
    log "Restoring kernel modules on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'Kernel module cleanup on $node_ip...'
        
        # /etc/modules-load.d/のKubernetes関連ファイル削除
        echo '  - Removing Kubernetes module files...'
        sudo rm -f /etc/modules-load.d/k8s.conf 2>/dev/null || true
        sudo rm -f /etc/modules-load.d/kubespray-*.conf 2>/dev/null || true
        sudo rm -f /etc/modules-load.d/crio.conf 2>/dev/null || true
        
        # モジュールアンロード（可能な場合）
        echo '  - Unloading kernel modules...'
        sudo modprobe -r br_netfilter 2>/dev/null || true
        sudo modprobe -r overlay 2>/dev/null || true
        sudo modprobe -r ip_vs 2>/dev/null || true
        sudo modprobe -r ip_vs_rr 2>/dev/null || true
        sudo modprobe -r ip_vs_wrr 2>/dev/null || true
        sudo modprobe -r ip_vs_sh 2>/dev/null || true
        sudo modprobe -r nf_conntrack 2>/dev/null || true
        
        echo '✅ Kernel module cleanup completed on $node_ip'
    " || log "⚠️ Failed to restore kernel modules on $node_ip"
done

# 7. sysctl設定復元
echo ""
echo "🔧 Step 7: Restoring sysctl configuration..."
for node_ip in $ALL_IPS; do
    log "Restoring sysctl configuration on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'sysctl configuration cleanup on $node_ip...'
        
        # Kubernetes関連sysctl設定削除
        echo '  - Removing Kubernetes sysctl files...'
        sudo rm -f /etc/sysctl.d/k8s.conf 2>/dev/null || true
        sudo rm -f /etc/sysctl.d/99-kubernetes-cri.conf 2>/dev/null || true
        sudo rm -f /etc/sysctl.d/99-kubespray.conf 2>/dev/null || true
        
        # IPv4フォワーディング無効化（デフォルトに戻す）
        echo '  - Disabling IP forwarding...'
        sudo sed -i '/net.ipv4.ip_forward=1/d' /etc/sysctl.conf 2>/dev/null || true
        echo 'net.ipv4.ip_forward=0' | sudo tee -a /etc/sysctl.conf > /dev/null
        
        # sysctl設定適用
        echo '  - Applying sysctl changes...'
        sudo sysctl -p > /dev/null 2>&1 || true
        
        echo '✅ sysctl cleanup completed on $node_ip'
    " || log "⚠️ Failed to restore sysctl on $node_ip"
done

# 8. パッケージクリーンアップ（オプション）
echo ""
read -p "🔄 Do you want to remove Kubernetes packages (kubelet, kubeadm, kubectl)? (yes/no): " remove_packages
if [ "$remove_packages" = "yes" ]; then
    echo "🔧 Step 8: Removing Kubernetes packages..."
    for node_ip in $ALL_IPS; do
        log "Removing Kubernetes packages on $node_ip"
        ssh jaist-lab@$node_ip "
            echo 'Package removal on $node_ip...'
            
            # Ubuntu/Debian
            if command -v apt-get >/dev/null 2>&1; then
                echo '  - Removing packages via apt...'
                sudo apt-mark unhold kubelet kubeadm kubectl 2>/dev/null || true
                sudo apt-get remove -y kubelet kubeadm kubectl 2>/dev/null || true
                sudo apt-get autoremove -y 2>/dev/null || true
                sudo apt-get purge -y kubelet kubeadm kubectl 2>/dev/null || true
            fi
            
            # CentOS/RHEL
            if command -v yum >/dev/null 2>&1; then
                echo '  - Removing packages via yum...'
                sudo yum remove -y kubelet kubeadm kubectl 2>/dev/null || true
            fi
            
            echo '✅ Package removal completed on $node_ip'
        " || log "⚠️ Failed to remove packages on $node_ip"
    done
else
    log "Skipping package removal"
fi

# 9. ファイアウォール設定（SSH接続維持）
echo ""
echo "🔧 Step 9: Configuring firewall (maintaining SSH access)..."
for node_ip in $ALL_IPS; do
    log "Configuring firewall on $node_ip"
    ssh jaist-lab@$node_ip "
        echo 'Firewall configuration on $node_ip...'
        
        # ufwの場合（Ubuntu）
        if command -v ufw >/dev/null 2>&1; then
            echo '  - Configuring ufw...'
            # SSH許可を確保してからufwを有効化
            sudo ufw allow ssh 2>/dev/null || true
            sudo ufw allow 22/tcp 2>/dev/null || true
            sudo ufw --force enable 2>/dev/null || true
            
            # Kubernetes関連ポートを明示的に閉じる
            ## sudo ufw deny 6443/tcp 2>/dev/null || true    # API server
            ## sudo ufw deny 2379:2380/tcp 2>/dev/null || true  # etcd
            ## sudo ufw deny 10250/tcp 2>/dev/null || true   # kubelet
            ## sudo ufw deny 10251/tcp 2>/dev/null || true   # kube-scheduler
            ## sudo ufw deny 10252/tcp 2>/dev/null || true   # kube-controller-manager
            ## sudo ufw deny 30000:32767/tcp 2>/dev/null || true  # NodePort range
        fi
        
        # firewalldの場合（CentOS/RHEL）
        if command -v firewall-cmd >/dev/null 2>&1; then
            echo '  - Configuring firewalld...'
            sudo systemctl enable firewalld 2>/dev/null || true
            sudo systemctl start firewalld 2>/dev/null || true
            
            # SSH許可
            sudo firewall-cmd --permanent --add-service=ssh 2>/dev/null || true
            sudo firewall-cmd --permanent --add-port=22/tcp 2>/dev/null || true
            
            # Kubernetes関連ポート削除
            sudo firewall-cmd --permanent --remove-port=6443/tcp 2>/dev/null || true
            sudo firewall-cmd --permanent --remove-port=2379-2380/tcp 2>/dev/null || true
            sudo firewall-cmd --permanent --remove-port=10250/tcp 2>/dev/null || true
            sudo firewall-cmd --permanent --remove-port=10251/tcp 2>/dev/null || true
            sudo firewall-cmd --permanent --remove-port=10252/tcp 2>/dev/null || true
            sudo firewall-cmd --permanent --remove-port=30000-32767/tcp 2>/dev/null || true
            
            sudo firewall-cmd --reload 2>/dev/null || true
        fi
        
        echo '✅ Firewall configuration completed on $node_ip'
    " || log "⚠️ Failed to configure firewall on $node_ip"
done

# 10. システム再起動確認
echo ""
read -p "🔄 Do you want to reboot all nodes to complete cleanup? (yes/no): " reboot_nodes
if [ "$reboot_nodes" = "yes" ]; then
    echo "🔧 Step 10: Rebooting all nodes..."
    for node_ip in $ALL_IPS; do
        log "Rebooting node $node_ip"
        echo "  Rebooting $node_ip..."
        ssh jaist-lab@$node_ip "sudo reboot" || log "⚠️ Failed to reboot $node_ip"
    done
    
    echo ""
    echo "⏳ Waiting for nodes to reboot (90 seconds)..."
    sleep 90
    
    # 再起動後接続確認
    echo "🔍 Checking nodes after reboot..."
    for node_ip in $ALL_IPS; do
        if ssh -o ConnectTimeout=10 jaist-lab@$node_ip "echo 'Node $node_ip is back online'" 2>/dev/null; then
            log "✅ Node $node_ip is back online"
            echo "  ✅ $node_ip: Online"
        else
            log "⚠️ Node $node_ip is not responding yet"
            echo "  ⚠️ $node_ip: Not responding yet"
        fi
    done
else
    log "Skipping node reboot"
fi

# 11. 最終確認とレポート
echo ""
echo "🔍 Final verification..."
log "Performing final verification"

# 接続確認
echo "📡 Testing SSH connectivity:"
all_ssh_ok=true
for node_ip in $ALL_IPS; do
    if ssh -o ConnectTimeout=5 jaist-lab@$node_ip "echo 'SSH OK'" >/dev/null 2>&1; then
        echo "  ✅ $node_ip: SSH accessible"
        log "✅ SSH connectivity verified for $node_ip"
    else
        echo "  ❌ $node_ip: SSH failed"
        log "❌ SSH connectivity failed for $node_ip"
        all_ssh_ok=false
    fi
done

# Kubernetesプロセス確認
echo ""
echo "🔍 Checking for remaining Kubernetes processes:"
all_clean=true
for node_ip in $ALL_IPS; do
    k8s_processes=$(ssh jaist-lab@$node_ip "ps aux | grep -E '(kubelet|kube-proxy|kube-api|kube-controller|kube-scheduler|etcd)' | grep -v grep | wc -l" 2>/dev/null || echo "unknown")
    if [ "$k8s_processes" = "0" ]; then
        echo "  ✅ $node_ip: No Kubernetes processes running"
        log "✅ No Kubernetes processes on $node_ip"
    elif [ "$k8s_processes" = "unknown" ]; then
        echo "  ⚠️ $node_ip: Could not check processes"
        log "⚠️ Could not check processes on $node_ip"
    else
        echo "  ⚠️ $node_ip: $k8s_processes Kubernetes processes still running"
        log "⚠️ $k8s_processes Kubernetes processes still running on $node_ip"
        all_clean=false
    fi
done

# ファイル確認
echo ""
echo "📁 Checking for remaining Kubernetes files:"
for node_ip in $ALL_IPS; do
    k8s_files=$(ssh jaist-lab@$node_ip "ls -d /etc/kubernetes /var/lib/kubelet /var/lib/etcd 2>/dev/null | wc -l" 2>/dev/null || echo "0")
    if [ "$k8s_files" = "0" ]; then
        echo "  ✅ $node_ip: Kubernetes files cleaned"
        log "✅ Kubernetes files cleaned on $node_ip"
    else
        echo "  ⚠️ $node_ip: Some Kubernetes files remain"
        log "⚠️ Some Kubernetes files remain on $node_ip"
    fi
done

# クリーンアップ完了
echo ""
echo "🎉 Kubernetes cluster cleanup completed!"
echo "📊 Cleanup Summary:"
echo "  - Kubernetes cluster: Removed"
echo "  - Containers & Images: Cleaned"
echo "  - Network configuration: Restored"
echo "  - System configuration: Restored"
if [ "$all_ssh_ok" = true ]; then
    echo "  - SSH access: ✅ Maintained"
else
    echo "  - SSH access: ⚠️ Some issues detected"
fi
echo "  - Firewall: ✅ Configured with SSH access"
echo ""
echo "📝 Detailed logs saved to: $LOG_DIR"
if [ "$all_clean" = true ] && [ "$all_ssh_ok" = true ]; then
    echo "🔧 Nodes are ready for reuse or new cluster deployment"
    log "🎉 Kubernetes cluster cleanup completed successfully - all checks passed"
else
    echo "⚠️ Some issues detected - check logs for details"
    log "⚠️ Kubernetes cluster cleanup completed with some issues"
fi
