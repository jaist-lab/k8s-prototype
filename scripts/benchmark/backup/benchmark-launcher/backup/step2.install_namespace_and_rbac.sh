#!/bin/bash

# Namespace作成
kubectl create namespace ml-training
kubectl get    namespace ml-training

# RBAC設定ファイル作成
cat  k8s/rbac.yaml

# RBAC適用
kubectl apply -f k8s/rbac.yaml
