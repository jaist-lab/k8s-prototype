#!/bin/bash
for node in master node101 node102 node103 node104 node105 dlcsv1 dlcsv2; do
    echo "=== Checking $node ==="
    ssh $node "sudo ls -la /etc/containerd/certs.d/master:32500/ 2>/dev/null && sudo cat /etc/containerd/certs.d/master:32500/hosts.toml || echo 'Configuration not found'"
    echo ""
done
