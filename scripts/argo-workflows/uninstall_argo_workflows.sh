#!/bin/bash

# Argo Workflows用namespace削除
kubectl delete -f https://github.com/argoproj/argo-workflows/releases/download/v3.7.1/install.yaml
kubectl delete namespace argo   
echo -e "\n=== Argo Workflowsアンインストール完了 ==="