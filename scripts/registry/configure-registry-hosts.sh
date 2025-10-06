#!/bin/bash

NODES="node101 node102 node103 node104 node105 dlcsv1 dlcsv2"

for node in $NODES; do
    echo "Configuring containerd on $node with hosts.toml..."
    
    # certs.d ディレクトリ作成
    ssh $node "sudo mkdir -p /etc/containerd/certs.d/master:32500"
    
    # hosts.toml ファイル作成
    ssh $node "sudo tee /etc/containerd/certs.d/master:32500/hosts.toml << 'HOSTCONFIG'
server = \"http://master:32500\"

[host.\"http://master:32500\"]
  capabilities = [\"pull\", \"resolve\", \"push\"]
  skip_verify = true
  plain_http = true
HOSTCONFIG"
    
    # containerd再起動
    ssh $node "sudo systemctl restart containerd"
    
    # 設定確認
    echo "Verifying configuration on $node..."
    ssh $node "sudo ls -la /etc/containerd/certs.d/master:32500/ && echo 'Configuration applied successfully' || echo 'Configuration failed'"
    
    echo "Node $node configured!"
    echo "---"
done

echo "All nodes configured with hosts.toml method!"
