#!/bin/bash

# Dashboard を使用するためのサービスアカウントを作成し、
# 認証のためにそのトークンを取得できます。

echo "1.サービス アカウントを作成します。(headamp-admin)"
kubectl create serviceaccount dashboard-admin -n kube-system


echo "2.アカウントに管理者権限を付与します。"
# cluster-admin権限をサービスアカウントにバインド
kubectl create clusterrolebinding dashboard-admin-binding \
  --clusterrole=cluster-admin \
  --serviceaccount=kube-system:dashboard-admin

echo "3.トークンを作成します。"
kubectl create token dashboard-admin -n kube-system --duration=24h

