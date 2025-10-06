#!/bin/bash
# run_01_light_model_benchmark.sh
#
# - 軽量モデル並列ベンチマーク
kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: lightweight-benchmark-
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
          {"model": "openai-community/gpt2", "task": "hellaswag", "batch": 64},
          {"model": "distilgpt2", "task": "mmlu", "batch": 128},
          {"model": "distilbert-base-uncased", "task": "arc_easy", "batch": 64},
          {"model": "distilbert-base-cased", "task": "winogrande", "batch": 128},
          {"model": "google/flan-t5-small", "task": "boolq", "batch": 64},
          {"model": "google-t5/t5-small", "task": "piqa", "batch": 128},
          {"model": "EleutherAI/gpt-neo-125M", "task": "lambada_openai", "batch": 64},
          {"model": "distilbert/distilroberta-base", "task": "openbookqa", "batch": 128}
        ]
EOF
