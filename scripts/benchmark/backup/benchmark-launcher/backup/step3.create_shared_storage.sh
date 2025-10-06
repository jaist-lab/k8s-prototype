#!/bin/bash

# ストレージ適用
kubectl apply -f k8s/storage.yaml

# PVC確認
kubectl get pvc -n ml-training

