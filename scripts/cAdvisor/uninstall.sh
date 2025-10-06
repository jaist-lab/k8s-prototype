#!/bin/bash
# 既存リソースを削除
kubectl delete daemonset cadvisor -n kube-system --ignore-not-found=true
kubectl delete service cadvisor -n kube-system --ignore-not-found=true
kubectl delete servicemonitor cadvisor -n kube-system --ignore-not-found=true

# Podの完全停止確認
kubectl get pods -n kube-system -l name=cadvisor