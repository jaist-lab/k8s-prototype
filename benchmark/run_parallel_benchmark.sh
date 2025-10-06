#!/bin/bash

# 複数モデル並列実行
kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: multi-benchmark-
  namespace: argo
spec:
  serviceAccountName: argo
  workflowTemplateRef:
    name: multi-model-benchmark-simple
  arguments:
    parameters:
    - name: experiment-matrix
      value: |
        [
          {"model": "gpt2", "task": "hellaswag", "batch": 32},
          {"model": "distilgpt2", "task": "mmlu", "batch": 16},
          {"model": "gpt2-medium", "task": "gsm8k", "batch": 8}
        ]
EOF