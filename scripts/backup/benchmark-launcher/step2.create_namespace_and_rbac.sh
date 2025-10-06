#!/bin/bash

# Namespace作成
kubectl create namespace ml-training
kubectl create namespace ml-benchmark

# RBAC適用
kubectl apply -f k8s/rbac.yaml
