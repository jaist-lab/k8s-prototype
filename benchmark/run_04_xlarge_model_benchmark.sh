#!/bin/bash
#
# run_04_verylarge_model_benchmark.sh
#
# - 超大型モデル専用ベンチマーク
kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: xlarge-benchmark-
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
          {"model": "google/flan-t5-xl", "task": "mmlu", "batch": 4}
        ]
EOF
