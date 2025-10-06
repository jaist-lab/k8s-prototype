#!/bin/bash

echo "step3 start..."

# Namespace作成
kubectl create namespace ml-training

# RBAC設定ファイル作成（GPU taint対応版）
cat k8s/rbac.yaml
# RBAC適用
kubectl apply -f k8s/rbac.yaml
