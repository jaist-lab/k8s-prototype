#!/bin/bash
# 現状確認スクリプト

echo "📊 GPU専用化前の現状確認"
echo "======================"

echo "=== ノード構成確認 ==="
kubectl get nodes -o custom-columns="NAME:.metadata.name,ROLE:.metadata.labels.node-role\.kubernetes\.io/control-plane,GPU:.status.allocatable.nvidia\.com/gpu,TAINT:.spec.taints[*].key"

echo ""
echo "=== 現在のPod配置状況 ==="
echo "GPUノード（dlcsv1）上のPod:"
kubectl get pods --all-namespaces -o wide | grep dlcsv1 | awk '{print $2 "/" $1 " (" $3 ")"}'

echo ""
echo "GPUノード（dlcsv2）上のPod:"
kubectl get pods --all-namespaces -o wide | grep dlcsv2 | awk '{print $2 "/" $1 " (" $3 ")"}'

echo ""
echo "=== システムコンポーネント配置先確認 ==="
echo "cert-manager系:"
kubectl get pods -n cert-manager -o wide | awk 'NR>1 {print $1 " -> " $7}'

echo ""
echo "kube-system主要コンポーネント:"
kubectl get pods -n kube-system -o wide | grep -E "(coredns|metrics-server|calico-kube-controllers)" | awk '{print $1 " -> " $7}'

echo ""
echo "=== 配置統計 ==="
GPU_PODS_BEFORE=$(kubectl get pods --all-namespaces -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
NON_GPU_PODS_BEFORE=$(kubectl get pods --all-namespaces -o wide | grep -E "(master|node10[1-4])" | wc -l)

echo "現在のGPUノード上Pod数: $GPU_PODS_BEFORE"
echo "現在の非GPUノード上Pod数: $NON_GPU_PODS_BEFORE"
echo ""
echo "✅ 現状確認完了"
echo ""
echo ""

# GPU Operator Toleration確認スクリプト

echo "🔍 GPU Operator Toleration確認"
echo "============================"

echo "=== GPU Operator Pod の事前Toleration確認 ==="
echo "【重要】以下のPodは事前にTolerationを持つため、Taint後もGPUノードに残ります（正常動作）"

echo ""
echo "nvidia-device-plugin-daemonset Toleration:"
kubectl describe daemonset nvidia-device-plugin-daemonset -n gpu-operator | grep -A 10 "Tolerations:" | head -8

echo ""
echo "nvidia-dcgm-exporter Toleration:"
kubectl describe daemonset nvidia-dcgm-exporter -n gpu-operator | grep -A 5 "Tolerations:" | head -6

echo ""
echo "=== GPU Operator配置状況 ==="
kubectl get pods -n gpu-operator -o wide | grep -E "(dlcsv1|dlcsv2)"

echo ""
echo "✅ GPU OperatorのToleration確認完了"
echo "💡 これらのPodはTaint設定後もGPUノードに残ります（正常動作）"


