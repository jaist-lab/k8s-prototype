#!/bin/bash
REGISTRY=${1:-"localhost:5000"}
IMAGE_NAME="optimum-benchmark"
TAG="v1.0"
IMAGE_REF="${REGISTRY}/${IMAGE_NAME}:${TAG}"

echo "Building Optimum Benchmark image with buildctl..."

# buildctlを使用してイメージをビルドし、レジストリにプッシュ
buildctl build \
  --frontend=dockerfile.v0 \
  --local=dockerfile=./docker \
  --local=context=./docker \
  --output="type=image,name=${IMAGE_REF},push=true"

echo "Image built and pushed: ${IMAGE_REF}"
