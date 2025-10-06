#!/bin/bash
echo "🔄 修正版監視システムインストール"
echo "============================="

# 既存削除
echo "=== 既存インストール削除 ==="
helm uninstall prometheus-cluster -n monitoring 2>/dev/null || echo "既存インストールなし"
# uninstall namespace
kubectl delete namespace monitoring
