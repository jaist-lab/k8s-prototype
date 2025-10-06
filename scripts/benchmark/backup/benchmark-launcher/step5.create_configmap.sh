#!/bin/bash

echo "step5 start..."

# ConfigMap作成
cat k8s/configmaps.yaml

kubectl apply -f k8s/configmaps.yaml

