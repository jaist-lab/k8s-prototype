#!/bin/bash

# DNS設定修正スクリプト (SSH経由)
# DNSConfigForming警告を解消するため、全ノードに統一されたresolv.confを配置

set -e

# カラー出力用
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 設定変数
PRIMARY_DNS="150.65.0.1"
KUBERNETES_RESOLV_FILE="/etc/kubernetes/resolv.conf"
SSH_USER="jaist-lab"

# ノード一覧（hosts.yamlから抽出）
declare -A NODES=(
    ["master"]="172.16.100.14"
    ["dlcsv1"]="172.16.100.31"
    ["dlcsv2"]="172.16.100.32"
    ["node101"]="172.16.100.101"
    ["node102"]="172.16.100.102"
    ["node103"]="172.16.100.103"
    ["node104"]="172.16.100.104"
    ["node105"]="172.16.100.105"
)

echo -e "${GREEN}==============================================================================${NC}"
echo -e "${GREEN} Kubernetes DNS Configuration Fix (SSH経由)${NC}"
echo -e "${GREEN} 目的: DNSConfigForming警告の解消${NC}"
echo -e "${GREEN}==============================================================================${NC}"

echo -e "${YELLOW}対象ノード一覧:${NC}"
for node in "${!NODES[@]}"; do
    echo "- $node (${NODES[$node]})"
done
echo ""

echo -e "${BLUE}実行内容:${NC}"
echo "- 各ノードに SSH 接続"
echo "- /etc/kubernetes/resolv.conf を作成"
echo "- DNS設定: nameserver $PRIMARY_DNS"
echo ""

read -p "全ノードでDNS設定を修正しますか？ (y/N): " confirm
if [[ ! $confirm =~ ^[Yy]$ ]]; then
    echo "処理を中止しました。"
    exit 0
fi

echo -e "${GREEN}DNS設定修正を開始します...${NC}"
echo ""

# SSH接続テスト関数
test_ssh_connection() {
    local host=$1
    local ip=$2
    
    echo -e "${BLUE}[$host] SSH接続テスト...${NC}"
    if ssh -o ConnectTimeout=5 -o BatchMode=yes ${SSH_USER}@${ip} "echo 'SSH OK'" >/dev/null 2>&1; then
        echo -e "${GREEN}[$host] SSH接続成功${NC}"
        return 0
    else
        echo -e "${RED}[$host] SSH接続失敗${NC}"
        return 1
    fi
}

# DNS設定実行関数
configure_dns() {
    local host=$1
    local ip=$2
    
    echo -e "${BLUE}[$host] DNS設定を開始...${NC}"
    
    # SSH経由でコマンド実行
    ssh ${SSH_USER}@${ip} << EOF
        # ディレクトリ作成
        echo "Creating /etc/kubernetes directory..."
        sudo mkdir -p /etc/kubernetes
        
        # 既存ファイルのバックアップ
        if [ -f ${KUBERNETES_RESOLV_FILE} ]; then
            echo "Backing up existing resolv.conf..."
            sudo cp ${KUBERNETES_RESOLV_FILE} ${KUBERNETES_RESOLV_FILE}.backup.\$(date +%Y%m%d_%H%M%S)
        fi
        
        # 新しいresolv.conf作成
        echo "Creating new resolv.conf..."
        echo "nameserver ${PRIMARY_DNS}" | sudo tee ${KUBERNETES_RESOLV_FILE}
        
        # 権限設定
        sudo chmod 644 ${KUBERNETES_RESOLV_FILE}
        
        # 内容確認
        echo "Verifying content:"
        cat ${KUBERNETES_RESOLV_FILE}
        
        # systemd-resolved状況確認（参考）
        echo "Current systemd-resolved status:"
        resolvectl status | grep -A 5 "DNS Servers:" || true
EOF
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}[$host] DNS設定完了${NC}"
        return 0
    else
        echo -e "${RED}[$host] DNS設定失敗${NC}"
        return 1
    fi
}

# メイン処理
success_count=0
failed_nodes=()

for node in "${!NODES[@]}"; do
    ip=${NODES[$node]}
    
    echo ""
    echo -e "${YELLOW}==================== $node (${ip}) ====================${NC}"
    
    # SSH接続テスト
    if test_ssh_connection "$node" "$ip"; then
        # DNS設定実行
        if configure_dns "$node" "$ip"; then
            ((success_count++))
        else
            failed_nodes+=("$node")
        fi
    else
        failed_nodes+=("$node")
    fi
done

# 結果表示
echo ""
echo -e "${GREEN}==============================================================================${NC}"
echo -e "${GREEN} 処理完了${NC}"
echo -e "${GREEN}==============================================================================${NC}"

echo -e "${GREEN}成功: $success_count/${#NODES[@]} ノード${NC}"

if [ ${#failed_nodes[@]} -gt 0 ]; then
    echo -e "${RED}失敗したノード:${NC}"
    for node in "${failed_nodes[@]}"; do
        echo "- $node"
    done
fi

if [ $success_count -eq ${#NODES[@]} ]; then
    echo ""
    echo -e "${YELLOW}次のステップ:${NC}"
    echo "1. k8s-cluster.yml に以下を追加:"
    echo "   kubelet_resolv_conf: /etc/kubernetes/resolv.conf"
    echo ""
    echo "2. kubelet設定を適用:"
    echo "   ansible-playbook -i inventory/production/hosts.yaml cluster.yml --tags kubelet"
    echo ""
    echo "3. 設定確認:"
    echo "   kubectl get events --all-namespaces | grep DNSConfigForming"
    echo ""
    echo -e "${GREEN}すべてのノードでDNS設定が完了しました！${NC}"
else
    echo ""
    echo -e "${YELLOW}一部のノードで失敗しました。手動で確認してください。${NC}"
    exit 1
fi
