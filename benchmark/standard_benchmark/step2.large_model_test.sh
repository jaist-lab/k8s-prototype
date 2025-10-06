#!/bin/bash
# 大規模モデルテスト実行スクリプト（修正版）

set -e  # エラー時に停止

echo "🚀 大規模モデルテスト開始"
echo "======================="

# テスト結果追跡
HF_RESULT=""
MULTI_GPU_RESULT=""

# 既存のPodをクリーンアップ
echo "既存のテストPodをクリーンアップ中..."
kubectl delete pod multi-gpu-workload-test --ignore-not-found=true

# マルチGPUテストは成功した場合のみ実行


if [ -f "multi-gpu-test.yaml" ]; then
    kubectl apply -f multi-gpu-test.yaml
    
    echo "マルチGPUテスト実行中..."
    kubectl wait --for=condition=PodScheduled pod/multi-gpu-workload-test --timeout=300s || {
        echo "⚠️ マルチGPUテストPod起動タイムアウト"
        kubectl describe pod multi-gpu-workload-test
    }
    
    # マルチGPUテスト完了待ち
    timeout 600 kubectl logs -f multi-gpu-workload-test 2>/dev/null || {
        echo "⚠️ マルチGPUテストログ表示タイムアウト"
    }
    
    kubectl wait --for=condition=ContainerStateTerminated pod/multi-gpu-workload-test --timeout=60s || {
        echo "⚠️ マルチGPUテスト実行タイムアウト"
    }
    
    # マルチGPUテスト結果確認
    echo ""
    echo "=== マルチGPUテスト結果 ==="
    kubectl logs multi-gpu-workload-test --tail=30
    
    MULTI_GPU_STATUS=$(kubectl get pod multi-gpu-workload-test -o jsonpath='{.status.phase}')
    MULTI_GPU_EXIT_CODE=$(kubectl get pod multi-gpu-workload-test -o jsonpath='{.status.containerStatuses[0].state.terminated.exitCode}' 2>/dev/null || echo "unknown")
    
    if [ "$MULTI_GPU_STATUS" = "Succeeded" ] && [ "$MULTI_GPU_EXIT_CODE" = "0" ]; then
        MULTI_GPU_RESULT="✅ 成功"
    else
        MULTI_GPU_RESULT="❌ 失敗"
    fi
    
    # マルチGPUテストクリーンアップ
    kubectl delete pod multi-gpu-workload-test
else
    echo "multi-gpu-test.yamlが見つかりません。マルチGPUテストをスキップします。"
    MULTI_GPU_RESULT="⚠️ スキップ"
fi

# 結果サマリー
echo ""
echo "📊 大規模モデルテスト結果"
echo "========================"
echo "Hugging Face Transformersテスト: $HF_RESULT"
echo "マルチGPUテスト: $MULTI_GPU_RESULT"

if [[ "$HF_RESULT" == *"成功"* ]]; then
    if [[ "$MULTI_GPU_RESULT" == *"成功"* || "$MULTI_GPU_RESULT" == *"スキップ"* ]]; then
        echo ""
        echo "🎉 テスト完了！"
        if [[ "$MULTI_GPU_RESULT" == *"成功"* ]]; then
            echo "次のステップ: 負荷テスト・パフォーマンス測定"
        fi
        exit 0
    else
        echo ""
        echo "⚠️ マルチGPUテストに問題がありました。"
        exit 1
    fi
fi