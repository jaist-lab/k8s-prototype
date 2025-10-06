#!/bin/bash
# PyTorch BERTベンチマークジョブ実行
# Namespace: ml-benchmark

# 単発実行
kubectl apply -f pytorch-bert-job.yaml

# 実行状況確認
kubectl get jobs -n ml-benchmark
kubectl get pods -n ml-benchmark

# ログ確認
POD_NAME=$(kubectl get pods -n ml-benchmark -l job-name=pytorch-bert-benchmark --no-headers | awk '{print $1}')
kubectl logs $POD_NAME -n ml-benchmark -f