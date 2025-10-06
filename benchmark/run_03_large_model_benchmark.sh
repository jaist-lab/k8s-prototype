#!/bin/bash
#
# run_03_large_model_benchmark.sh
#
# - 大型モデル並列ベンチマーク
kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: large-benchmark-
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
          {"model": "openai-community/gpt2-large", "task": "hellaswag", "batch": 16},
          {"model": "google/flan-t5-large", "task": "mmlu", "batch": 8}
        ]
EOF
