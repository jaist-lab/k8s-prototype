#!/bin/bash
#
# run_02_midium_model_benchmark.sh
#
# - 中型モデル並列ベンチマーク
kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: medium-benchmark-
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
          {"model": "openai-community/gpt2-medium", "task": "hellaswag", "batch": 32},
          {"model": "bert-base-uncased", "task": "squad", "batch": 16},
          {"model": "roberta-base", "task": "mmlu", "batch": 32},
          {"model": "google/flan-t5-base", "task": "gsm8k", "batch": 16}
        ]
EOF
