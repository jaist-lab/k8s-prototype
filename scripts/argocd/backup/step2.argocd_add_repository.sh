#!/bin/bash
# ArgoCD Helmリポジトリ設定

echo "📦 ArgoCD Helmリポジトリ設定"
echo "========================="

# ArgoCDリポジトリ追加
helm repo add argo https://argoproj.github.io/argo-helm

# リポジトリ更新
helm repo update

# 利用可能なバージョン確認
echo "利用可能なArgoCDバージョン:"
helm search repo argo/argo-cd --versions | head -10

echo "✅ ArgoCD Helmリポジトリ設定完了"
