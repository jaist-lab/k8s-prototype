#!/bin/bash

# H100 GPUジョブ起動テスト
curl -X POST http://pytorch-jobs.local/api/jobs \
  -H "Content-Type: application/json" \
  -d '{
    "name": "h100-test-job-'$(date +%s)'",
    "model": "microsoft/DialoGPT-medium",
    "nodes": 1,
    "gpus_per_node": 4,
    "batch_size": 64,
    "max_steps": 200
  }'

# ジョブ一覧確認
curl http://pytorch-jobs.local/api/jobs | jq .
