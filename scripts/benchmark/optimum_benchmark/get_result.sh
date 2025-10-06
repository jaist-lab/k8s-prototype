#!/bin/bash

# 結果ディレクトリ確認
kubectl exec job/optimum-benchmark-cuda-job -- find /app/results -type f -name "*.json" -o -name "*.csv"

# ローカルに結果をコピー
POD_NAME=$(kubectl get pod -l app=optimum-benchmark --no-headers -o custom-columns=":metadata.name" | head -1)
kubectl cp default/$POD_NAME:/app/results ./benchmark-results

# 結果確認
ls -la ./benchmark-results/
