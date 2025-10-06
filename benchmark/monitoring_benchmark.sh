#!/bin/bash

# 実行状況確認
kubectl get workflows -n argo | grep -E "(lightweight|medium|large|xlarge)-benchmark"

# 詳細監視
kubectl get pods -n argo -l workflows.argoproj.io/workflow | grep benchmark

# リソース使用量確認
kubectl top pod -n argo | grep benchmark

# 結果確認スクリプト
for pod in $(kubectl get pods -n argo | grep benchmark | awk '{print $1}'); do
  echo "=== Results from $pod ==="
  kubectl logs $pod -n argo -c main | grep -A 20 "BENCHMARK RESULT" 2>/dev/null || echo "No results yet"
  echo ""
done
