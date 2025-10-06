#!/bin/bash
# 監視統合問題の個別診断

echo "🔧 監視統合問題診断"
echo "=================="

echo "=== ServiceMonitor確認 ==="
kubectl get servicemonitor -n monitoring nvidia-dcgm-exporter -o yaml | grep -A 5 -B 5 "labels:"

echo ""
echo "=== Prometheus設定確認 ==="
kubectl get prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus -o jsonpath='{.spec.serviceMonitorNamespaceSelector}' | jq .

echo ""
echo "=== DCGM Service確認 ==="
kubectl get svc -n gpu-operator -l app=nvidia-dcgm-exporter

echo ""
echo "=== 解決策 ==="
echo "1. ServiceMonitor再作成: kubectl delete servicemonitor -n monitoring nvidia-dcgm-exporter; kubectl apply -f dcgm-servicemonitor.yaml"
echo "2. Prometheus設定更新: kubectl patch prometheus -n monitoring prometheus-cluster-kube-prometheus-prometheus --type='merge' -p='{\"spec\":{\"serviceMonitorNamespaceSelector\":{\"matchNames\":[\"monitoring\",\"gpu-operator\"]}}}'"
