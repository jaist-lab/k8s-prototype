#!/bin/bash

echo "=== Optimum Benchmark 監視スクリプト ==="

while true; do
    clear
    echo "=== $(date) ==="
    
    echo "Job状況:"
    kubectl get job -l app=optimum-benchmark
    
    echo -e "\nPod状況:"
    kubectl get pod -l app=optimum-benchmark -o wide
    
    echo -e "\nPVC状況:"
    kubectl get pvc benchmark-results-pvc
    
    POD_NAME=$(kubectl get pod -l app=optimum-benchmark --no-headers -o custom-columns=":metadata.name" 2>/dev/null | head -1)
    if [ ! -z "$POD_NAME" ]; then
        echo -e "\nPod詳細:"
        kubectl describe pod $POD_NAME | grep -A 3 "Status:\|Node:\|Events:" | tail -10
        
        # Podが実行中の場合、GPU使用状況確認
        if kubectl get pod $POD_NAME -o jsonpath='{.status.phase}' | grep -q "Running"; then
            echo -e "\nGPU使用状況:"
            kubectl exec $POD_NAME -- nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null || echo "GPU情報取得失敗"
        fi
    fi
    
    echo -e "\n[Ctrl+C で終了] 次回更新まで 30秒..."
    sleep 30
done
