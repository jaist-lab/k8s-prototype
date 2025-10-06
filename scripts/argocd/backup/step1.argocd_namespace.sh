#!/bin/bash
# ArgoCD専用ネームスペース作成

echo "📦 ArgoCD専用ネームスペース作成"
echo "============================"

# argocd ネームスペース作成
kubectl create namespace argocd

# ネームスペースにラベル付与
kubectl label namespace argocd purpose=gitops
kubectl label namespace argocd app.kubernetes.io/name=argocd

# 作成確認
kubectl get namespace argocd --show-labels

echo "✅ ArgoCD専用ネームスペース作成完了"
