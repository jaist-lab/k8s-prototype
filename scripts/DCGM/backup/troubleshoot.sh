#!/bin/bash
# gpu-auto-recovery.sh - 自動修復スクリプト

echo "🔧 GPU自動修復スクリプト"
echo "======================"

# NFD Worker状態確認・修復
NFD_PODS=$(kubectl get pods -n gpu-operator -l app=node-feature-discovery --no-headers | grep -v Running | wc -l)
if [ "$NFD_PODS" -gt 0 ]; then
    echo "NFD Worker Pod修復中..."
    kubectl delete pods -n gpu-operator -l app=node-feature-discovery
    sleep 30
fi

# GPU Device Plugin状態確認・修復
DEVICE_PODS=$(kubectl get pods -n gpu-operator -l app=nvidia-device-plugin-daemonset --no-headers | grep -v Running | wc -l)
if [ "$DEVICE_PODS" -gt 0 ]; then
    echo "Device Plugin Pod修復中..."
    kubectl delete pods -n gpu-operator -l app=nvidia-device-plugin-daemonset
    sleep 30
fi

# 修復後確認
echo "修復後状況確認..."
kubectl get pods -n gpu-operator

echo "✅ 自動修復完了"
