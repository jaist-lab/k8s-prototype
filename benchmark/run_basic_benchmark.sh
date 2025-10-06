#!/bin/bash

kubectl create -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: simple-benchmark-
  namespace: argo
spec:
  serviceAccountName: argo
  workflowTemplateRef:
    name: ml-benchmark-simple
  arguments:
    parameters:
    - name: model-name
      value: "gpt2"
    - name: tasks
      value: "hellaswag"
    - name: batch-size
      value: "16"
    - name: num-fewshot
      value: "5"
EOF