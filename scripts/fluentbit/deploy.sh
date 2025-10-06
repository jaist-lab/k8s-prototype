#!/bin/bash
# deploy.sh
# Fluent Bitのデプロイスクリプト
# このスクリプトは、Fluent BitをKubernetesクラスターにデプロイします。
# 使用方法:
# 1. このスクリプトを実行する前に、Kubernetesクラスターがセットアップされていることを確認してください。
# 2. スクリプトを実行するには、以下のコマンドを使用します:
#    ./deploy.sh
# 3. スクリプトは、Fluent BitのConfigMap、RBAC、DaemonSet、およびServiceを適用します。  
# Fluent Bitのディレクトリに移動

# ConfigMap の適用
kubectl apply -f ./fluentbit-configmap.yaml

# RBAC の適用
kubectl apply -f ./fluentbit-rbac.yaml

# DaemonSet の適用
kubectl apply -f ./fluentbit-daemonset.yaml

# Service の適用
kubectl apply -f ./fluentbit-service.yaml

# デプロイ状態確認
kubectl get daemonset -n kube-system fluent-bit
kubectl get pods -n kube-system -l k8s-app=fluent-bit
