#!/bin/bash
# cAdvisor deploy

# 現在のノード状況確認
echo "1.現在のノード状況確認"
kubectl get nodes -o wide

# GPU専用化確認
echo"2.GPU専用化確認"
kubectl describe nodes dlcsv1 dlcsv2 | grep Taints

# 監視システム確認
echo "3.監視システム確認"
kubectl get pods -n monitoring | grep prometheus

# install 
# マニフェストファイルを適用
echo "4.deployment manifests"
kubectl apply -f cadvisor-daemonset.yaml

# デプロイ状況確認
echo "5.install monitor"
kubectl get daemonset cadvisor -n kube-system

# 全ノードでの稼働確認
echo "6.稼働確認"
kubectl get pods -n kube-system -l name=cadvisor -o wide
