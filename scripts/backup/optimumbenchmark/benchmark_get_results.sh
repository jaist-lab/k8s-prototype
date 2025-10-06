#!/bin/bash
# Step 5: ベンチマーク結果取得  

# 結果ディレクトリ確認
kubectl exec -n ml-benchmark deployment/benchmark-dashboard -- ls -la /results

# 特定ベンチマーク結果表示
kubectl exec -n ml-benchmark deployment/benchmark-dashboard -- cat /results/pytorch-bert/benchmark_report.json