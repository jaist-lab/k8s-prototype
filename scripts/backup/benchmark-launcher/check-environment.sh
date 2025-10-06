#!/bin/bash

echo "=== PyTorch Job Launcher 環境確認 ==="

# BuildKit確認
echo "1. BuildKit環境確認..."
if [ -n "$BUILDKIT_HOST" ]; then
    echo "✓ BUILDKIT_HOST: $BUILDKIT_HOST"
else
    echo "⚠ BUILDKIT_HOST not set"
    echo "  解決: export BUILDKIT_HOST=tcp://127.0.0.1:1234"
fi

if command -v buildctl &> /dev/null; then
    echo "✓ buildctl command available"
    if buildctl debug workers > /dev/null 2>&1; then
        echo "✓ BuildKit connection successful"
    else
        echo "✗ BuildKit connection failed"
    fi
else
    echo "✗ buildctl command not found"
fi

# ディレクトリ構造確認
echo ""
echo "2. ディレクトリ構造確認..."
required_dirs=("k8s" "backend" "frontend" "docker" "optimum-configs" "benchmark-results")
for dir in "${required_dirs[@]}"; do
    if [ -d "./$dir" ]; then
        echo "✓ $dir/"
    else
        echo "✗ $dir/ (missing)"
    fi
done

# 必要ファイル確認
echo ""
echo "3. 必要ファイル確認..."
required_files=(
    "docker/optimum-benchmark.Containerfile"
    "docker/scripts/run_benchmark.py"
    "backend/Dockerfile"
    "backend/main.py"
    "backend/requirements.txt"
    "frontend/Dockerfile"
)

for file in "${required_files[@]}"; do
    if [ -f "./$file" ]; then
        echo "✓ $file"
    else
        echo "✗ $file (missing)"
    fi
done

echo ""
echo "=== 環境確認完了 ==="
echo "問題がある場合は、該当するStepを再実行してください"
