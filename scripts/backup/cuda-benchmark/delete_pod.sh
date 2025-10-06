#!/bin/bash
# nbody ベンチマーク実行スクリプト (DLCsv1
# DLCsv1: NVIDIA Tesla V100 16GB
# https://docs.nvidia.com/deeplearning/frameworks/pytorch-release-notes/

# 終了後に削除
kubectl delete pod nbody-dlcsv1 -n ml-benchmark