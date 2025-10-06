#!/bin/bash
# 既存Pod移動前確認スクリプト

echo "📊 既存Pod移動前の状況確認"
echo "========================"

echo "=== GPUノード上の全Pod確認 ==="
echo "dlcsv1上のPod:"
kubectl get pods --all-namespaces -o wide | grep dlcsv1 | awk '{print $2 "/" $1 " (" $3 ")"}'

echo ""
echo "dlcsv2上のPod:"
kubectl get pods --all-namespaces -o wide | grep dlcsv2 | awk '{print $2 "/" $1 " (" $3 ")"}'

echo ""
echo "=== 移動対象Pod特定 ==="
echo "GPU Operator Pod（移動不要）:"
kubectl get pods -n gpu-operator -o wide | grep -E "(dlcsv1|dlcsv2)" | awk '{print $1 " -> " $7 " (保持)"}'

echo ""
echo "システムPod（移動対象）:"
kubectl get pods --all-namespaces -o wide | grep -E "(dlcsv1|dlcsv2)" | grep -v gpu-operator | awk '{print $2 "/" $1 " -> " $7 " (移動対象)"}'

echo ""
echo "=== 移動対象統計 ==="
TOTAL_PODS=$(kubectl get pods --all-namespaces -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
GPU_OPERATOR_PODS=$(kubectl get pods -n gpu-operator -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
MIGRATION_TARGET=$((TOTAL_PODS - GPU_OPERATOR_PODS))

echo "GPUノード上総Pod数: $TOTAL_PODS"
echo "GPU Operator Pod数: $GPU_OPERATOR_PODS （保持）"
echo "移動対象Pod数: $MIGRATION_TARGET"

if [ $MIGRATION_TARGET -gt 0 ]; then
    echo "⚠️ $MIGRATION_TARGET 個のPodを手動移動する必要があります"
else
    echo "✅ 移動対象Podはありません"
fi

# 既存Pod安全移動スクリプト

echo "🔄 既存Pod安全移動"
echo "=================="

echo "=== Phase 1: DaemonSet以外のPod移動 ==="

# cert-manager系Pod移動
echo "cert-manager系Pod移動中..."
kubectl get pods -n cert-manager -o wide | grep -E "(dlcsv1|dlcsv2)" | while read line; do
    POD_NAME=$(echo $line | awk '{print $1}')
    echo "  移動中: $POD_NAME"
    kubectl delete pod $POD_NAME -n cert-manager
done

# kube-system系Pod移動（DaemonSet以外）
echo ""
echo "kube-system系Pod移動中..."
for deployment in coredns metrics-server calico-kube-controllers dns-autoscaler kubernetes-dashboard; do
    echo "  $deployment 移動中..."
    kubectl rollout restart deployment $deployment -n kube-system 2>/dev/null || echo "    $deployment not found"
done

# kubernetes-dashboard系Pod移動
echo ""
echo "kubernetes-dashboard系Pod移動中..."
kubectl get pods -n kubernetes-dashboard -o wide 2>/dev/null | grep -E "(dlcsv1|dlcsv2)" | while read line; do
    POD_NAME=$(echo $line | awk '{print $1}')
    echo "  移動中: $POD_NAME"
    kubectl delete pod $POD_NAME -n kubernetes-dashboard 2>/dev/null || true
done

# local-path-storage系Pod移動
echo ""
echo "local-path-storage系Pod移動中..."
kubectl rollout restart deployment local-path-provisioner -n local-path-storage 2>/dev/null || echo "  local-path-provisioner not found"

echo ""
echo "⏳ Pod移動完了待ち（60秒）..."
sleep 60

echo "✅ 既存Pod安全移動完了"
