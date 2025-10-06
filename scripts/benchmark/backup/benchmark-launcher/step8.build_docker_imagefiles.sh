#!/bin/bash

echo "step8 start..."

# プライベートレジストリ設定
REGISTRY="master:32500"

# Backend ビルド
echo "Building Backend API image..."
docker build -t ${REGISTRY}/pytorch-job-api:latest backend/

# Frontend ビルド
echo "Building Frontend image..."
docker build -t ${REGISTRY}/pytorch-job-frontend:latest frontend/

# プライベートレジストリにプッシュ
echo "Pushing to private registry..."
docker push ${REGISTRY}/pytorch-job-api:latest
docker push ${REGISTRY}/pytorch-job-frontend:latest

# PyTorchベースイメージもプライベートレジストリに登録
docker pull pytorch/pytorch:2.1.0-cuda12.1-cudnn8-devel
docker tag pytorch/pytorch:2.1.0-cuda12.1-cudnn8-devel ${REGISTRY}/pytorch-gpu:2.1.0-cuda12.1
docker push ${REGISTRY}/pytorch-gpu:2.1.0-cuda12.1

# CPU用軽量イメージ
docker pull pytorch/pytorch:2.1.0-cpu
docker tag pytorch/pytorch:2.1.0-cpu ${REGISTRY}/pytorch-cpu:2.1.0
docker push ${REGISTRY}/pytorch-cpu:2.1.0

# イメージ確認
echo "Private registry images:"
curl -X GET http://master:32500/v2/_catalog
