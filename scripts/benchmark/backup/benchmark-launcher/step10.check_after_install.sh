#!/bin/bash


# Pod 状況確認
kubectl get pods -n ml-training -o wide

# サービス確認
kubectl get services -n ml-training

# Ingress確認
kubectl get ingress -n ml-training

# Pod配置状況確認
echo "=== Pod配置状況 ==="
kubectl get pods -n ml-training -o custom-columns=NAME:.metadata.name,NODE:.spec.nodeName,STATUS:.status.phase,IMAGE:.spec.containers[0].image

# NodePort経由でアクセス（Ingressがない場合）
echo "NodePort Access: http://master:31080"
