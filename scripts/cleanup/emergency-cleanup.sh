#!/bin/bash
# 緊急時最小限クリーンナップスクリプト

# このスクリプトは、Kubernetesクラスタの緊急時の手動クリーンアップを行います。
echo "🚨 Emergency manual cleanup starting..."

# 1. 全ノードでKubernetesサービス停止
for ip in 172.16.100.14 172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104; do
    echo "Stopping services on $ip..."
    ssh jaist-lab@$ip "
        sudo systemctl stop kubelet
        sudo systemctl stop containerd
        sudo systemctl stop docker 2>/dev/null || true
        sudo systemctl stop etcd 2>/dev/null || true
        sudo pkill -f kube 2>/dev/null || true
    " &
done
wait

# 2. ファイル削除
for ip in 172.16.100.14 172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104; do
    echo "Cleaning files on $ip..."
    ssh jaist-lab@$ip "
        sudo rm -rf /etc/kubernetes/
        sudo rm -rf /var/lib/kubelet/
        sudo rm -rf /var/lib/etcd/
        sudo rm -rf /etc/cni/
        sudo rm -rf ~/.kube/

        # 不要なイメージを削除
        sudo crictl rmi --prune
        # 不要なコンテナを削除
        sudo crictl rm $(sudo crictl ps -aq --state=exited)
        
    " &
done
wait

echo "✅ Emergency cleanup completed"
