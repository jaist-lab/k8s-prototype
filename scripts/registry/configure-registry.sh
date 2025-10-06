#!/bin/bash

NODES="node101 node102 node103 node104 node105 dlcsv1 dlcsv2"
REGISTRY_ENDPOINT="master:32500"

for node in $NODES; do
    echo "Configuring containerd on $node..."
    
    # containerd設定をバックアップ
    ssh $node "sudo cp /etc/containerd/config.toml /etc/containerd/config.toml.backup.$(date +%Y%m%d)"
    
    # insecure registry設定を追加
    ssh $node "sudo tee -a /etc/containerd/config.toml << 'CONFIG'

# Private Registry Configuration
[plugins.\"io.containerd.grpc.v1.cri\".registry.configs.\"$REGISTRY_ENDPOINT\".tls]
  insecure_skip_verify = true
[plugins.\"io.containerd.grpc.v1.cri\".registry.configs.\"$REGISTRY_ENDPOINT\".transport]
  protocol = \"http\"
[plugins.\"io.containerd.grpc.v1.cri\".registry.mirrors.\"$REGISTRY_ENDPOINT\"]
  endpoint = [\"http://$REGISTRY_ENDPOINT\"]
CONFIG"
    
    # containerd再起動
    ssh $node "sudo systemctl restart containerd"
    
    # 設定確認
    echo "Checking containerd status on $node..."
    ssh $node "sudo systemctl is-active containerd"
    
    echo "Node $node configured successfully!"
    echo "---"
done

echo "All nodes configured. Testing registry access..."
