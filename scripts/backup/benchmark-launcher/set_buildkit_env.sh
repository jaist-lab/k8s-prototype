#!/bin/bash

# ユーザーの.bashrcに環境変数を追加
echo 'export BUILDKIT_HOST=tcp://127.0.0.1:1234' >> ~/.bashrc

# 現在のセッションに適用
source ~/.bashrc

# 設定確認
echo $BUILDKIT_HOST
buildctl debug workers

# 期待される出力例：
# tcp://127.0.0.1:1234
# ID                              PLATFORMS
# 4mhcqruetoxemjzuy2rgmzm6h       linux/amd64,linux/arm64,linux/amd64/v2,linux/amd64/v3,linux/amd64/v4

