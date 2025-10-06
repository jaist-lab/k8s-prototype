#!/bin/bash
# 本格的なMLワークロード全体テスト実行スクリプト

echo "🚀 本格的なMLワークロード全体テスト"
echo "=================================="

# テスト結果の総合管理
declare -A TEST_RESULTS

# Phase 1: 基本フレームワークテスト
echo ""
echo "📋 Phase 1: 基本フレームワークテスト開始"
echo "======================================="

if ./step1.basic_ml_framework_test.sh; then
    TEST_RESULTS["basic_frameworks"]="✅ 成功"
    echo "✅ Phase 1 完了"
else
    TEST_RESULTS["basic_frameworks"]="❌ 失敗"
    echo "❌ Phase 1 失敗"
fi

# Phase 2: 大規模モデルテスト
echo ""
echo "📋 Phase 2: 大規模モデルテスト開始"
echo "================================="

if ./step2.large_model_test.sh; then
    TEST_RESULTS["large_models"]="✅ 成功"
    echo "✅ Phase 2 完了"
else
    TEST_RESULTS["large_models"]="❌ 失敗"
    echo "❌ Phase 2 失敗"
fi

# Phase 3: 負荷テスト・ベンチマーク
echo ""
echo "📋 Phase 3: 負荷テスト・ベンチマーク開始"
echo "====================================="

if ./step3.stress_benchmark_test.sh; then
    TEST_RESULTS["stress_benchmark"]="✅ 成功"
    echo "✅ Phase 3 完了"
else
    TEST_RESULTS["stress_benchmark"]="❌ 失敗"
    echo "❌ Phase 3 失敗"
fi

# 最終結果サマリー
echo ""
echo "🎯 本格的なMLワークロードテスト最終結果"
echo "======================================"
echo "Phase 1 - 基本フレームワーク: ${TEST_RESULTS["basic_frameworks"]}"
echo "Phase 2 - 大規模モデル: ${TEST_RESULTS["large_models"]}"
echo "Phase 3 - 負荷・ベンチマーク: ${TEST_RESULTS["stress_benchmark"]}"

# 成功カウント
success_count=0
for result in "${TEST_RESULTS[@]}"; do
    if [[ "$result" == *"成功"* ]]; then
        ((success_count++))
    fi
done

echo ""
echo "📊 成功率: $success_count/3 Phase"

if [ $success_count -eq 3 ]; then
    echo ""
    echo "🎉🎉🎉 全テスト成功！🎉🎉🎉"
    echo "H100 NVL × 8GPU環境での本格的なMLワークロード実行準備完了"
    echo ""
    echo "次のステップ:"
    echo "- 本格的なトレーニングジョブの実行"
    echo "- GPU監視・アラート設定"
    echo "- リソース管理・スケジューリング設定"
    echo "- 本番ワークロードのデプロイ"
    
    exit 0
else
    echo ""
    echo "⚠️ 一部のテストに失敗しました"
    echo "失敗したPhaseのログを確認して問題を解決してください"
    
    exit 1
fi
