#!/bin/bash

echo "step4 start..."

# ストレージ適用
cat k8s/storage.yaml
kubectl apply -f k8s/storage.yaml

# PVC確認
kubectl get pvc -n ml-training
