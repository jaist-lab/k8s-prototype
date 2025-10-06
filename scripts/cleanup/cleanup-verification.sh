#!/bin/bash
# クリーンアップ検証スクリプト

echo "🔍 Kubernetes Cleanup Verification"
echo "================================="

MASTER_IP="172.16.100.14"
WORKER_IPS="172.16.100.31 172.16.100.32 172.16.100.101 172.16.100.102 172.16.100.103 172.16.100.104"
ALL_IPS="$MASTER_IP $WORKER_IPS"

check_ssh() {
    local node_ip=$1
    if ssh -o ConnectTimeout=5 jaist-lab@$node_ip "echo 'SSH OK'" >/dev/null 2>&1; then
        echo "  ✅ $node_ip: SSH accessible"
        return 0
    else
        echo "  ❌ $node_ip: SSH failed"
        return 1
    fi
}

check_k8s_processes() {
    local node_ip=$1
    local processes=$(ssh jaist-lab@$node_ip "ps aux | grep -E '(kubelet|kube-proxy|kube-api|kube-controller|kube-scheduler|etcd)' | grep -v grep | wc -l" 2>/dev/null || echo "unknown")
    if [ "$processes" = "0" ]; then
        echo "  ✅ $node_ip: No K8s processes"
        return 0
    else
        echo "  ⚠️ $node_ip: $processes K8s processes running"
        return 1
    fi
}

check_k8s_files() {
    local node_ip=$1
    local files_exist=$(ssh jaist-lab@$node_ip "[ -d /etc/kubernetes ] && echo 'exists' || echo 'clean'" 2>/dev/null || echo "unknown")
    if [ "$files_exist" = "clean" ]; then
        echo "  ✅ $node_ip: K8s files cleaned"
        return 0
    else
        echo "  ⚠️ $node_ip: K8s files still present"
        return 1
    fi
}

# 検証実行
echo "📡 SSH Connectivity Check:"
for ip in $ALL_IPS; do
    check_ssh $ip
done

echo ""
echo "🔍 Kubernetes Processes Check:"
for ip in $ALL_IPS; do
    check_k8s_processes $ip
done

echo ""
echo "📁 Kubernetes Files Check:"
for ip in $ALL_IPS; do
    check_k8s_files $ip
done

echo ""
echo "🎯 Cleanup verification completed"