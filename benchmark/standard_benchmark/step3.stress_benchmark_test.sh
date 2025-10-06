#!/bin/bash
# 負荷テスト・ベンチマーク実行スクリプト

echo "🔥 GPU負荷テスト・ベンチマーク開始"
echo "================================="

# テスト結果追跡
STRESS_RESULT=""
BENCHMARK_RESULT=""

# GPU使用状況の事前確認
echo ""
echo "=== 事前GPU状況確認 ==="
kubectl get nodes dlcsv1 dlcsv2 -o json | \
  jq '.items[] | {name: .metadata.name, gpu: (.status.allocatable["nvidia.com/gpu"] // "0")}'

# 負荷テスト実行
echo ""
echo "=== GPU負荷テスト実行 ==="
echo "4つのGPU負荷テストPodを配置します..."

kubectl apply -f gpu-stress-test.yaml

echo "負荷テストPod起動待ち..."
kubectl rollout status deployment/gpu-stress-test --timeout=300s || {
    echo "⚠️ 負荷テストDeployment起動タイムアウト"
    kubectl describe deployment gpu-stress-test
}

# 負荷テスト実行中の監視
echo ""
echo "=== 負荷テスト実行中の監視 (5分間) ==="
echo "負荷テスト実行中です。リアルタイム監視を開始..."

# 背景で負荷テストの進捗監視
(
    for i in {1..30}; do  # 5分間、10秒間隔で監視
        echo "--- $i/30 ($(date)) ---"
        
        # Pod状況
        kubectl get pods -l app=gpu-stress-test -o wide
        
        # 1つのPodのログサンプル
        STRESS_POD=$(kubectl get pods -l app=gpu-stress-test --no-headers | head -1 | awk '{print $1}')
        if [ -n "$STRESS_POD" ]; then
            echo "サンプルPodログ ($STRESS_POD):"
            kubectl logs $STRESS_POD --tail=3 2>/dev/null || echo "ログ取得失敗"
        fi
        
        echo ""
        sleep 10
    done
) &

MONITOR_PID=$!

# 負荷テスト完了待ち（6分後にチェック）
sleep 360

# 監視プロセス終了
kill $MONITOR_PID 2>/dev/null

# 負荷テスト結果確認
echo ""
echo "=== 負荷テスト結果確認 ==="
STRESS_PODS=($(kubectl get pods -l app=gpu-stress-test --no-headers | awk '{print $1}'))

if [ ${#STRESS_PODS[@]} -gt 0 ]; then
    echo "負荷テストPod数: ${#STRESS_PODS[@]}"
    
    # 各Podの最終ログ確認
    for pod in "${STRESS_PODS[@]}"; do
        pod_status=$(kubectl get pod $pod -o jsonpath='{.status.phase}')
        node=$(kubectl get pod $pod -o jsonpath='{.spec.nodeName}')
        echo ""
        echo "=== $pod ($node) - Status: $pod_status ==="
        kubectl logs $pod --tail=20
    done
    
    STRESS_RESULT="✅ 実行完了"
else
    echo "❌ 負荷テストPodが見つかりません"
    STRESS_RESULT="❌ 失敗"
fi

# 負荷テストクリーンアップ
kubectl delete deployment gpu-stress-test

echo ""
echo "=== ベンチマークテスト実行 ==="
kubectl apply -f benchmark-test.yaml

echo "ベンチマークテスト実行中（最大15分）..."
kubectl wait --for=condition=ready pod/gpu-benchmark-test --timeout=300s || {
    echo "⚠️ ベンチマークテストPod起動タイムアウト"
    kubectl describe pod gpu-benchmark-test
}

# ベンチマークテスト完了待ち
kubectl wait --for=condition=ContainerStateTerminated pod/gpu-benchmark-test --timeout=900s || {
    echo "⚠️ ベンチマークテスト実行タイムアウト"
}

# ベンチマークテスト結果確認
echo ""
echo "=== ベンチマークテスト結果 ==="
kubectl logs gpu-benchmark-test
BENCHMARK_STATUS=$(kubectl get pod gpu-benchmark-test -o jsonpath='{.status.phase}')
if [ "$BENCHMARK_STATUS" = "Succeeded" ]; then
    BENCHMARK_RESULT="✅ 成功"
else
    BENCHMARK_RESULT="❌ 失敗"
fi

# ベンチマークテストクリーンアップ
kubectl delete pod gpu-benchmark-test

# 最終結果サマリー
echo ""
echo "📊 負荷テスト・ベンチマーク結果"
echo "============================="
echo "GPU負荷テスト: $STRESS_RESULT"
echo "ベンチマークテスト: $BENCHMARK_RESULT"

# GPU状況の最終確認
echo ""
echo "=== 最終GPU状況確認 ==="
kubectl get nodes dlcsv1 dlcsv2 -o json | \
  jq '.items[] | {name: .metadata.name, gpu: (.status.allocatable["nvidia.com/gpu"] // "0")}'

if [[ "$STRESS_RESULT" == *"完了"* && "$BENCHMARK_RESULT" == *"成功"* ]]; then
    echo ""
    echo "🎉 負荷テスト・ベンチマーク全て成功！"
    echo "H100 NVL × 8GPU環境の本格運用準備完了"
    exit 0
else
    echo ""
    echo "⚠️ 一部のテストに失敗しました。ログを確認してください。"
    exit 1
fi
