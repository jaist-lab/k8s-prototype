#!/bin/bash

# Headlamp を使用するためのサービスアカウントを作成し、
# 認証のためにそのトークンを取得できます。

echo "1.サービス アカウントを作成します。(headamp-admin)"
kubectl -n kube-system create serviceaccount headlamp-admin

echo "2.アカウントに管理者権限を付与します。"
kubectl create clusterrolebinding headlamp-admin --serviceaccount=kube-system:headlamp-admin --clusterrole=cluster-admin

echo "3.トークンを作成します。"
kubectl create token headlamp-admin -n kube-system --duration 24h
