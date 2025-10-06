#!/bin/bash

# GPU Operatorのアンインストール
helm uninstall gpu-operator -n gpu-operator

# ネームスペースの削除
kubectl delete namespace gpu-operator

# GPUノードの設定クリーンアップ（必要に応じて）
for node_ip in 172.16.100.31 172.16.100.32; do
    echo "Cleaning up $node_ip..."
    ssh jaist-lab@$node_ip "
        # NVIDIA Container Runtime設定削除
        sudo rm -f /etc/containerd/config.toml.backup
        
        # containerd再起動
        sudo systemctl restart containerd
    "
done

# GPU関連のCRD削除
kubectl delete crd clusterpolicies.nvidia.com 
kubectl delete crd nvidiadrivers.nvidia.com 

# GPUノードのラベル削除（GPU Operatorが追加したもの）
kubectl label nodes dlcsv1 dlcsv2 nvidia.com/gpu.present- 
kubectl label nodes dlcsv1 dlcsv2 nvidia.com/gpu.family- 
kubectl label nodes dlcsv1 dlcsv2 nvidia.com/gpu.machine- 
kubectl label nodes dlcsv1 dlcsv2 nvidia.com/gpu.product- 
kubectl label nodes dlcsv1 dlcsv2 nvidia.com/gpu.count- 
kubectl label nodes dlcsv1 dlcsv2 nvidia.com/gpu.memory- 
echo "GPU Operator完全削除完了"
