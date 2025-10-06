#!/bin/bash

echo "step2 start..."

# Training Operator インストール
kubectl apply -k "github.com/kubeflow/training-operator/manifests/overlays/standalone?ref=v1.5.0"

# インストール確認
kubectl get pods -n kubeflow
kubectl wait --for=condition=ready pod -l control-plane=kubeflow-training-operator  -n kubeflow --timeout=300s
