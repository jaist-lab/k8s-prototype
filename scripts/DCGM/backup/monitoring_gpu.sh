#!/bin/bash
# GPU監視スクリプト

set -e

echo "📊 GPU使用率監視"
echo "================"

# DCGM Exporterの確認
check_dcgm_exporter() {
    echo "🔍 DCGM Exporter状況確認..."
    
    DCGM_PODS=$(kubectl get pods -n gpu-operator -l app=nvidia-dcgm-exporter --no-headers | wc -l)
    if [ "$DCGM_PODS" -gt 0 ]; then
        echo "✅ DCGM Exporter: $DCGM_PODS個のPodが実行中"
        
        # DCGM Exporterのエンドポイント確認
        DCGM_POD=$(kubectl get pods -n gpu-operator -l app=nvidia-dcgm-exporter --no-headers | head -1 | awk '{print $1}')
        echo "📊 DCGM Exporterメトリクス確認:"
        kubectl exec -n gpu-operator $DCGM_POD -- curl -s localhost:9400/metrics | grep "DCGM_FI_DEV_GPU_UTIL" | head -3 || echo "メトリクス取得失敗"
    else
        echo "⚠️ DCGM Exporterが見つかりません"
    fi
}

# GPU使用状況の直接確認
check_gpu_direct() {
    echo ""
    echo "🖥️ GPU使用状況（nvidia-smi経由）:"
    
    for node in dlcsv1 dlcsv2; do
        echo "=== $node ==="
        
        # そのノードで動作しているGPUを使用するPodを検索
        GPU_POD=$(kubectl get pods -o wide | grep $node | grep -E "(gpu-|nvidia)" | head -1 | awk '{print $1}')
        
        if [ -n "$GPU_POD" ]; then
            echo "GPU使用Pod: $GPU_POD"
            kubectl exec $GPU_POD -- nvidia-smi --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null || {
                echo "nvidia-smi実行失敗（Podが存在しない可能性があります）"
            }
        else
            echo "GPU使用Podなし - 一時的なPodでチェック"
            
            # 一時的なPodを作成してGPU状況確認
            kubectl run temp-gpu-check-$node --image=nvidia/cuda:11.8-base-ubuntu20.04 \
                --overrides="{
                    \"spec\": {
                        \"nodeSelector\": {\"kubernetes.io/hostname\": \"$node\"},
                        \"tolerations\": [
                            {\"key\": \"dedicated\", \"operator\": \"Equal\", \"value\": \"gpu-compute\", \"effect\": \"NoSchedule\"},
                            {\"key\": \"nvidia.com/gpu\", \"operator\": \"Exists\", \"effect\": \"NoSchedule\"}
                        ],
                        \"containers\": [{
                            \"name\": \"temp-gpu-check\",
                            \"image\": \"nvidia/cuda:11.8-base-ubuntu20.04\",
                            \"resources\": {\"limits\": {\"nvidia.com/gpu\": \"1\"}},
                            \"command\": [\"nvidia-smi\", \"--query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total\", \"--format=csv,noheader,nounits\"]
                        }],
                        \"restartPolicy\": \"Never\"
                    }
                }" \
                --rm -i --timeout=60s 2>/dev/null || echo "GPU状況確認失敗"
        fi
        echo ""
    done
}

# GPUリソース割り当て状況
check_gpu_allocation() {
    echo "📊 GPUリソース割り当て状況:"
    
    echo "=== ノード別GPU総数 ==="
    kubectl get nodes -l workload-type=gpu-compute -o json | \
        jq -r '.items[] | "\(.metadata.name): Total=" + (.status.allocatable["nvidia.com/gpu"] // "0") + ", Available=" + ((.status.allocatable["nvidia.com/gpu"] // "0") | tostring)'
    
    echo ""
    echo "=== GPU使用中のPod一覧 ==="
    kubectl get pods --all-namespaces -o json | \
        jq -r '.items[] | select(.spec.containers[]?.resources.limits["nvidia.com/gpu"]) | "\(.metadata.namespace)/\(.metadata.name): GPU=" + (.spec.containers[0].resources.limits["nvidia.com/gpu"] // "0") + " on " + (.spec.nodeName // "pending")'
}

# メイン実行
main() {
    check_dcgm_exporter
    check_gpu_direct
    check_gpu_allocation
    
    echo ""
    echo "📚 継続監視のための便利コマンド:"
    echo "  - リアルタイム監視: watch -n 5 'kubectl exec \$(kubectl get pods -l app=gpu-load-test --no-headers | head -1 | awk \"{print \\\$1}\") -- nvidia-smi'"
    echo "  - DCGM メトリクス: kubectl exec -n gpu-operator \$(kubectl get pods -n gpu-operator -l app=nvidia-dcgm-exporter --no-headers | head -1 | awk '{print \$1}') -- curl -s localhost:9400/metrics | grep GPU"
    echo "  - GPU温度アラート: kubectl exec \$GPU_POD -- nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits | awk '\$1 > 80 {print \"High temp: \" \$1 \"°C\"}'"
}

# 実行
main