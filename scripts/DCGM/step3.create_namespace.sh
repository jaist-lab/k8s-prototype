#!/bin/bash

# NVIDIAのHelmリポジトリを追加
helm repo add nvidia https://helm.ngc.nvidia.com/nvidia

# リポジトリの更新
helm repo update

# 利用可能なGPU Operatorバージョンの確認
helm search repo nvidia/gpu-operator --versions | head -10

# GPU Operator namespace削除・再作成
kubectl delete namespace gpu-operator 2>/dev/null || echo "namespace gpu-operator なし"
sleep 10

# gpu-operator専用ネームスペースの作成
kubectl create namespace gpu-operator

# ネームスペース確認
kubectl get namespaces | grep gpu-operator


