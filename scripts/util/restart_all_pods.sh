#!/bin/bash
# 名前空間ごとに順次再起動
for ns in $(kubectl get ns -o name | cut -d/ -f2 | grep -v kube-); do
  echo "Restarting deployments in namespace: $ns"
  kubectl rollout restart deployment -n $ns
  sleep 30  # 各名前空間間で待機
done
