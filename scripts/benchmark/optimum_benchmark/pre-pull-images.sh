#!/bin/bash

echo "=== PyTorch Image Pre-pull Script ==="

# GPUノード取得
GPU_NODES=($(kubectl get nodes -o json | jq -r '.items[] | select(.status.allocatable."nvidia.com/gpu" != null) | .metadata.name'))

if [ ${#GPU_NODES[@]} -eq 0 ]; then
    echo "❌ GPUノードが見つかりません"
    exit 1
fi

echo "GPUノード: ${GPU_NODES[*]}"
echo "イメージ: pytorch/pytorch:2.4.0-cuda12.1-cudnn9-devel"

# 各GPUノードでイメージをプル
for node in "${GPU_NODES[@]}"; do
    echo "📥 Pre-pulling image on $node..."
    
    kubectl run temp-pull-$node \
        --image=pytorch/pytorch:2.4.0-cuda12.1-cudnn9-devel \
        --rm -i --restart=Never \
        --overrides="{
            \"spec\": {
                \"nodeSelector\": {\"kubernetes.io/hostname\": \"$node\"},
                \"tolerations\": [{\"key\": \"dedicated\", \"operator\": \"Equal\", \"value\": \"gpu-compute\", \"effect\": \"NoSchedule\"}],
                \"containers\": [{
                    \"name\": \"temp-pull\", 
                    \"image\": \"pytorch/pytorch:2.4.0-cuda12.1-cudnn9-devel\",
                    \"command\": [\"echo\", \"Image pulled successfully on $node\"]
                }]
            }
        }" > /dev/null &
done

echo "⏳ Waiting for all image pulls to complete..."
wait

echo "✅ Image pre-pull completed on all GPU nodes"
echo "💡 Now you can run deploy.sh for fast pod startup"
