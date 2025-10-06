#!/bin/bash

# Step 1: ストレージ設定 StorageClass作成
kubectl delete -f storage.yaml

# Step 2: ConfigMap適用
kubectl delete -f configmap.yaml

# Step 3: ダッシュボード起動
kubectl delete -f dashboard.yaml

# Job削除
kubectl delete jobs --all -n ml-benchmark

# CronJob削除
kubectl delete cronjobs --all -n ml-benchmark

# Step 4: 名前空間作成 Namespace作成
kubectl delete -f namespace.yaml


echo "ベンチマーク環境の削除が完了しました。"
