#!/bin/bash
# uninstall.sh
# Fluent Bitのアンインストールスクリプト
# このスクリプトは、Fluent BitをKubernetesクラスターからアンインストールします。
# 使用方法:
# 1. このスクリプトを実行する前に、Kubernetesクラスターがセットアップされていることを確認してください。
# 2. スクリプトを実行するには、以下のコマンドを使用します:
#    ./uninstall.sh
# 3. スクリプトは、Fluent BitのConfigMap、RBAC、DaemonSet、およびServiceを削除します。


kubectl delete -f ./fluentbit-configmap.yaml

# RBAC の適用
kubectl delete -f ./fluentbit-rbac.yaml

# DaemonSet の適用
kubectl delete -f ./fluentbit-daemonset.yaml

# Service の適用
kubectl delete -f ./fluentbit-service.yaml

