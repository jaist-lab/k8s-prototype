#!/bin/bash

echo "step9 start..."

# デプロイメント実行
kubectl apply -f k8s/deployments.yaml

# デプロイ状況確認
kubectl rollout status deployment/pytorch-job-api -n ml-training --timeout=300s
kubectl rollout status deployment/pytorch-job-frontend -n ml-training --timeout=300s
```
