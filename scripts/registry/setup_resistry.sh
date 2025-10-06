#!/bin/bash

kubectl create namespace registry

kubectl apply -f pv-registry.yaml
kubectl apply -f pvc-registry.yaml
kubectl apply -f registry-config.yaml
kubectl apply -f registry-deployment.yaml
kubectl apply -f registry-service.yaml

# Pod状態確認
kubectl get pods -n registry -o wide

# Service状態確認
kubectl get service -n registry

# PVC状態確認
kubectl get pvc -n registry

# ログ確認
kubectl logs -n registry deployment/registry

