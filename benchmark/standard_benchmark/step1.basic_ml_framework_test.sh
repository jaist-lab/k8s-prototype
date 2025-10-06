#!/bin/bash
# 基本MLフレームワークテスト実行スクリプト

echo "�� 基本MLフレームワークテスト開始"
echo "==============================="

# テスト結果追跡
PYTORCH_RESULT=""
TENSORFLOW_RESULT=""

# PyTorchテスト実行
echo ""
echo "=== PyTorch H100テスト実行 ==="
kubectl apply -f pytorch-test.yaml

echo "PyTorchテスト実行中..."
kubectl wait --for=condition=ready pod/pytorch-h100-test --timeout=300s || {
    echo "⚠️ PyTorchテストPod起動タイムアウト"
    kubectl describe pod pytorch-h100-test
}

# PyTorchテスト完了待ち
kubectl wait --for=condition=ContainerStateTerminated pod/pytorch-h100-test --timeout=600s || {
    echo "⚠️ PyTorchテスト実行タイムアウト"
}

# PyTorchテスト結果確認
echo ""
echo "=== PyTorchテスト結果 ==="
kubectl logs pytorch-h100-test
PYTORCH_STATUS=$(kubectl get pod pytorch-h100-test -o jsonpath='{.status.phase}')
if [ "$PYTORCH_STATUS" = "Succeeded" ]; then
    PYTORCH_RESULT="✅ 成功"
else
    PYTORCH_RESULT="❌ 失敗"
fi

# PyTorchテストクリーンアップ
kubectl delete pod pytorch-h100-test

echo ""
echo "=== TensorFlow H100テスト実行 ==="
kubectl apply -f tensorflow-test.yaml

echo "TensorFlowテスト実行中..."
kubectl wait --for=condition=ready pod/tensorflow-h100-test --timeout=300s || {
    echo "⚠️ TensorFlowテストPod起動タイムアウト"
    kubectl describe pod tensorflow-h100-test
}

# TensorFlowテスト完了待ち
kubectl wait --for=condition=ContainerStateTerminated pod/tensorflow-h100-test --timeout=600s || {
    echo "⚠️ TensorFlowテスト実行タイムアウト"
}

# TensorFlowテスト結果確認
echo ""
echo "=== TensorFlowテスト結果 ==="
kubectl logs tensorflow-h100-test
TENSORFLOW_STATUS=$(kubectl get pod tensorflow-h100-test -o jsonpath='{.status.phase}')
if [ "$TENSORFLOW_STATUS" = "Succeeded" ]; then
    TENSORFLOW_RESULT="✅ 成功"
else
    TENSORFLOW_RESULT="❌ 失敗"
fi

# TensorFlowテストクリーンアップ
kubectl delete pod tensorflow-h100-test

# 結果サマリー
echo ""
echo "📊 基本MLフレームワークテスト結果"
echo "================================"
echo "PyTorch H100テスト: $PYTORCH_RESULT"
echo "TensorFlow H100テスト: $TENSORFLOW_RESULT"

if [[ "$PYTORCH_RESULT" == *"成功"* && "$TENSORFLOW_RESULT" == *"成功"* ]]; then
    echo ""
    echo "🎉 基本MLフレームワークテスト全て成功！"
    echo "次のステップ: 大規模モデルテストの実行"
    exit 0
fi
