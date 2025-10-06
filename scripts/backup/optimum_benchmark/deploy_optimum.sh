#!/bin/bash

# 新しい環境のデプロイ
kubectl apply -f optimum-jupyter-deployment.yaml

# デプロイ状況確認
kubectl get pods -n optimum-benchmark -w

echo " "
echo " "
echo "# Jupyter Lab接続テスト"
echo "curl -I http://172.16.100.14:30888"
echo " "
echo "# ブラウザでアクセス"
echo "# http://172.16.100.14:30888"
echo " "
echo " "
