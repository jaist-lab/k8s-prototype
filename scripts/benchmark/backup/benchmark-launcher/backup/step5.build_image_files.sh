#!/bin/bash

# レジストリ設定（ローカルの場合）
REGISTRY="localhost:5000"  # または your-registry.com

# Backend ビルド
docker build -t ${REGISTRY}/pytorch-job-api:latest backend/
docker push ${REGISTRY}/pytorch-job-api:latest


# Frontend ビルド
docker build -t ${REGISTRY}/pytorch-job-frontend:latest frontend/
docker push ${REGISTRY}/pytorch-job-frontend:latest
