#!/bin/bash

# NodePortサービスを作成
kubectl apply -f dashboard_nodeport.yaml

# ポート確認
kubectl get svc -n kube-system
echo "ブラウザで以下にアクセス"
echo "https://172.16.100.14:30443"
