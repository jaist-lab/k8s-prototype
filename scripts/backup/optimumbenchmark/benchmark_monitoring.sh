#!/bin/bash
# Step 5: ベンチマーク監視
# Job一覧
kubectl get jobs -n ml-benchmark

# Pod状況
kubectl get pods -n ml-benchmark

# CronJob状況
kubectl get cronjobs -n ml-benchmark

# リソース使用量
kubectl top pods -n ml-benchmark