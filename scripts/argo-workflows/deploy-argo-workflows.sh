#!/bin/bash

# Argo Workflows用namespace作成
kubectl create namespace argo

# 公式マニフェストで一括インストール
kubectl apply -n argo -f https://github.com/argoproj/argo-workflows/releases/download/v3.7.1/install.yaml

# Wait for the Argo server pod to be in Running state
echo "=== Waiting for Argo server pod to be in Running state ==="
kubectl wait --for=condition=Ready pod -l app=argo-server -n argo --timeout=180s

# 権限設定の追加
kubectl apply -f workflow-rbac.yaml -n argo
# 権限が正しく設定されているか確認
kubectl auth can-i create workflowtaskresults --as=system:serviceaccount:argo:argo -n argo
kubectl auth can-i create workflowtaskresults --as=system:serviceaccount:argo:default -n argo
echo "# 両方とも "yes" が返ることを確認"

# 認証無効化設定
# 認証を無効にしてHTTPアクセスを可能にする
kubectl patch configmap workflow-controller-configmap -n argo --type merge -p '{"data":{"config":""}}'

# argo-serverのデプロイメント設定変更
kubectl patch deployment argo-server -n argo --type='json' -p='[
  {"op": "replace", "path": "/spec/template/spec/containers/0/args", "value": ["server", "--auth-mode=server", "--secure=false"]},
  {"op": "replace", "path": "/spec/template/spec/containers/0/readinessProbe/httpGet/scheme", "value": "HTTP"}
]'

# NodePortでの外部アクセス設定
kubectl apply -f workflow-nodeport.yaml -n argo

# argo-serverの再起動
kubectl rollout restart deployment argo-server -n argo

# ポッドの状態確認
kubectl get pods -n argo -l app=argo-server

# 正常起動の確認（HTTPアクセス可能になるまで待機）
kubectl logs -n argo -l app=argo-server | grep "secure=false"
# ノードIP確認
kubectl get nodes -o wide | head -2

# サービス確認
kubectl get svc argo-server -n argo

# UI URL（HTTPアクセス）
echo "Argo Workflows UI: http://<node-ip>:32746"


#  template: |cpu and gpu
kubectl apply  -f ./workflow_template_cpu.yaml -n argo 
kubectl apply  -f ./workflow_template_gpu.yaml -n argo
kubectl apply  -f ./workflow_nodeport.yaml -n argo

# Restart the argo-server deployment to apply changes
kubectl rollout restart deployment/argo-server -n argo

# NodePort確認
kubectl get svc argo-server -n argo -o yaml | grep nodePort
echo -e "\n=== Argo Workflowsインストール完了 ==="

# インストール確認
kubectl get all -n argo
echo -e "\nArgo Server URL: http://<NodeIP>:32746"
echo "Argo Workflows UI: http://<Your-Node-IP>:32746"
echo "Argo Workflows CLI: https://argoproj.github.io/argo-workflows/cli-installation/"
echo "Argo Workflows Documentation: https://argoproj.github.io/argo-workflows/"

