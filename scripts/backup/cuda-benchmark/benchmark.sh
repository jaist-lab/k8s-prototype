#!/bin/bash
# nbody ベンチマーク実行スクリプト (DLCsv1)
# DLCsv1: NVIDIA Tesla V100 16GB
# https://docs.nvidia.com/deeplearning/frameworks/pytorch-release-notes/rel_21-03.html#rel_21-03
# Pod 作成
kubectl apply -f nbody-pod-dlcsv1.yaml


