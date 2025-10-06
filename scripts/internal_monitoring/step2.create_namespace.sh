#!/bin/bash
# 監視用ネームスペース作成

echo "📦 監視用ネームスペース作成"
echo "========================="

# monitoring ネームスペース作成
kubectl create namespace monitoring

# ネームスペースにラベル付与
kubectl label namespace monitoring purpose=monitoring

# 作成確認
kubectl get namespace monitoring --show-labels

echo "✅ 監視用ネームスペース作成完了"

# Prometheus Operator インストール

echo "📊 Prometheus Operator インストール"
echo "================================="

# kube-prometheus-stack リポジトリ追加
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

# 利用可能バージョン確認
helm search repo prometheus-community/kube-prometheus-stack --versions | head -5

echo "✅ Prometheus Operator リポジトリ準備完了"
