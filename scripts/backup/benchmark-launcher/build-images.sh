#!/bin/bash

# BuildKit設定
export BUILDKIT_HOST=tcp://127.0.0.1:1234
REGISTRY=${1:-"localhost:5000"}

echo "=== BuildKit動作確認 ==="
if ! buildctl debug workers > /dev/null 2>&1; then
    echo "Error: BuildKit connection failed"
    echo "解決方法:"
    echo "  1. sudo systemctl restart buildkit"
    echo "  2. sudo systemctl status buildkit"
    echo "  3. sudo journalctl -u buildkit --lines=20"
    exit 1
fi

echo "✓ BuildKit接続確認完了"
echo "Registry: ${REGISTRY}"

# 現在のディレクトリ確認
if [ ! -d "./docker" ] || [ ! -d "./backend" ] || [ ! -d "./frontend" ]; then
    echo "Error: Required directories not found"
    echo "Make sure you're in the benchmark-launcher directory"
    exit 1
fi

echo "✓ ディレクトリ構造確認完了"

echo ""
echo "=== イメージビルド準備完了 ==="
echo "このスクリプトは Step 9 で使用します"
