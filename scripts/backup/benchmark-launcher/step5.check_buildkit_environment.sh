#!/bin/bash

# BuildKit TCP接続設定（重要）
export BUILDKIT_HOST=tcp://127.0.0.1:1234

# buildkitdサービス状態確認
sudo systemctl status buildkit

# BuildKit動作確認
buildctl debug workers

# 期待される出力例：
# ID                              PLATFORMS
# 4mhcqruetoxemjzuy2rgmzm6h       linux/amd64,linux/arm64,linux/amd64/v2,linux/amd64/v3,linux/amd64/v4
# lg3mu1kcof1koftvp2u70knau       linux/amd64,linux/arm64,linux/amd64/v2,linux/amd64/v3,linux/amd64/v4

# 動作しない場合のトラブルシューティング
if ! buildctl debug workers > /dev/null 2>&1; then
    echo "Error: BuildKit connection failed"
    echo "解決方法1: sudo systemctl restart buildkit"
    echo "解決方法2: sudo chmod 666 /run/buildkit/buildkitd.sock"
    echo "解決方法3: TCP接続確認 - BUILDKIT_HOST=tcp://127.0.0.1:1234 buildctl debug workers"
    exit 1
fi

echo "✓ BuildKit接続確認完了"
