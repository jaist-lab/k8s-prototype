#!/bin/bash

# 未設定ならばdlcsv1に接続
nodename=${1:-dlcsv1}

echo "kubernetes run for $nodename"

# ubuntu22.04で起動する
kubectl run test-terminal --image=ubuntu:22.04 --rm -it \
  --overrides="{\"spec\":{\"nodeName\":\"$nodename\",\"tolerations\":[{\"key\":\"dedicated\",\"operator\":\"Equal\",\"value\":\"gpu-compute\",\"effect\":\"NoSchedule\"}]}}" \
  -- bash

