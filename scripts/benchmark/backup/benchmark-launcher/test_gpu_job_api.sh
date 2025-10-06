#!/bin/bash

# GPUジョブ起動テスト
curl -X POST http://pytorch-jobs.local/api/jobs \
  -H "Content-Type: application/json" \
  -d '{
    "name": "gpu-test-job-123",
    "model": "microsoft/DialoGPT-medium",
    "nodes": 1,
    "gpus_per_node": 1,
    "batch_size": 32,
    "max_steps": 100
  }'

# ジョブ一覧確認
curl http://pytorch-jobs.local/api/jobs
