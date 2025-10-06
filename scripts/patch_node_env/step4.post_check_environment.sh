#!/bin/bash
# Pod移動効果確認スクリプト

echo "📊 Taint効果確認"
echo "==============="

echo "=== Pod配置変化確認 ==="
echo "GPUノード（dlcsv1）現在のPod:"
kubectl get pods --all-namespaces -o wide | grep dlcsv1 | awk '{print $2 "/" $1 " (" $3 ")"}'

echo ""
echo "GPUノード（dlcsv2）現在のPod:"
kubectl get pods --all-namespaces -o wide | grep dlcsv2 | awk '{print $2 "/" $1 " (" $3 ")"}'

echo ""
echo "=== システムコンポーネント移動確認 ==="
echo "cert-manager系移動確認:"
kubectl get pods -n cert-manager -o wide | awk 'NR>1 {print $1 " -> " $7}'

echo ""
echo "kube-system主要コンポーネント移動確認:"
kubectl get pods -n kube-system -o wide | grep -E "(coredns|metrics-server)" | awk '{print $1 " -> " $7}'

echo ""
echo "=== 移動効果統計 ==="
GPU_PODS_AFTER=$(kubectl get pods --all-namespaces -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
GPU_OPERATOR_PODS=$(kubectl get pods -n gpu-operator -o wide | grep -E "(dlcsv1|dlcsv2)" | wc -l)
OTHER_PODS_ON_GPU=$((GPU_PODS_AFTER - GPU_OPERATOR_PODS))
NON_GPU_PODS_AFTER=$(kubectl get pods --all-namespaces -o wide | grep -E "(master|node10[1-4])" | wc -l)

echo "Taint設定後のGPUノード上Pod数: $GPU_PODS_AFTER"
echo "  ├── GPU Operator Pod数: $GPU_OPERATOR_PODS （正常：残る）"
echo "  └── その他Pod数: $OTHER_PODS_ON_GPU （目標：最小化）"
echo "非GPUノード上Pod数: $NON_GPU_PODS_AFTER"

echo ""
echo "=== 専用化度評価 ==="
if [ $OTHER_PODS_ON_GPU -le 2 ]; then
    echo "🎉 優秀: GPUノードがほぼ完全に専用化されました"
    SPECIALIZATION_RATE=95
elif [ $OTHER_PODS_ON_GPU -le 5 ]; then
    echo "✅ 良好: GPUノード専用化が成功しました"
    SPECIALIZATION_RATE=85
elif [ $OTHER_PODS_ON_GPU -le 10 ]; then
    echo "⚠️ 部分的成功: 一部システムPodがまだ残っています"
    SPECIALIZATION_RATE=70
else
    echo "❌ 要確認: 多くのシステムPodがまだGPUノードにあります"
    SPECIALIZATION_RATE=50
fi

echo "GPU専用化率: 約${SPECIALIZATION_RATE}%"
echo ""
echo "✅ Taint効果確認完了"

sleep 15

echo ""
echo "非Toleration Pod配置確認:"
NON_TOLERATION_NODE=$(kubectl get pod non-gpu-taint-test -o jsonpath='{.spec.nodeName}' 2>/dev/null)
if [[ "$NON_TOLERATION_NODE" =~ ^(master|node10[1-4])$ ]]; then
    echo "✅ 成功: 非Toleration Podが非GPUノード（$NON_TOLERATION_NODE）に配置されました"
else
    echo "❌ 警告: 非Toleration PodがGPUノード（$NON_TOLERATION_NODE）に配置されています"
fi

# クリーンアップ
kubectl delete pod gpu-taint-validation non-gpu-taint-test --ignore-not-found=true

echo ""
echo "✅ GPU可用性テスト完了"

