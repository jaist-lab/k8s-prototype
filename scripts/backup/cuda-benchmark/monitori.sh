#!/bin/bash
# nbody ベンチマーク実行スクリプト (DLCsv1
# DLCsv1: NVIDIA Tesla V100 16GB
# https://docs.nvidia.com/deeplearning/frameworks/pytorch-release-notes/

# 実行確認
kubectl get pod nbody-dlcsv1 -n ml-benchmark

# ログ確認（ベンチマーク結果）
kubectl logs nbody-dlcsv1 -n ml-benchmark