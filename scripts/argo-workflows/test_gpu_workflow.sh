#!/bin/bash

# GPU Benchmarkの実行
kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: gpu-test-
  namespace: argo
spec:
  workflowTemplateRef:
    name: gpu-benchmark
  arguments:
    parameters:
    - name: batch-size
      value: "16"
EOF

# 実行確認
kubectl get workflows -n argo
kubectl get pods -n argo -o wide

# GPU実行結果のログ確認
kubectl logs -n argo $(kubectl get pods -n argo -l workflows.argoproj.io/workflow | grep gpu-test | awk '{print $1}' | head -1) -c main
