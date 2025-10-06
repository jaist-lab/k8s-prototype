#!/bin/bash

# PyTorchJob確認
kubectl get pytorchjobs -n ml-training

# Pod詳細確認（GPU配置）
kubectl get pods -n ml-training -o wide

# ログ確認（GPU認識確認）
JOB_NAME=$(kubectl get pytorchjobs -n ml-training --no-headers | tail -1 | awk '{print $1}')
echo "Monitoring job: $JOB_NAME"
kubectl logs -f -n ml-training ${JOB_NAME}-master-0
