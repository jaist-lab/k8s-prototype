#!/bin/bash
while true; do
    echo "=== $(date) ==="
    echo "PyTorchJobs:"
    kubectl get pytorchjobs -n ml-training
    echo ""
    echo "GPU Pods:"
    kubectl get pods -n ml-training -l gpu-enabled=true -o wide
    echo ""
    echo "GPU Node Status:"
    ssh dlcsv1 "nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total --format=csv"
    ssh dlcsv2 "nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total --format=csv"
    echo ""
    sleep 30
done
