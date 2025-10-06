#!/bin/bash

# GPU使用状況確認（Pod内から）
kubectl exec -it ${JOB_NAME}-master-0 -n ml-training -- nvidia-smi

# H100ノードでのGPU確認
ssh dlcsv1 "nvidia-smi"
ssh dlcsv2 "nvidia-smi"

# GPU リソース確認
kubectl describe nodes dlcsv1 dlcsv2 | grep -A 10 -B 5 "nvidia.com/gpu"
