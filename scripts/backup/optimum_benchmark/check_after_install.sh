#!/bin/bash


# Pod状態確認
kubectl get pods -n optimum-benchmark

# ログ確認（初回起動時は10-15分かかる）
kubectl logs -n optimum-benchmark -l app=optimum-jupyter -f

# パッケージインストール確認
kubectl exec -n optimum-benchmark -l app=optimum-jupyter -- pip list | grep -E "(torch|transform|optimum)"
