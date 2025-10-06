#!/bin/bash

# kube-proxy メトリクス設定修正（監視システム構築前実行）

echo "kube-proxy メトリクス設定修正"
echo "==============================="

echo "=== 現在の設定確認 ==="
kubectl get configmap kube-proxy -n kube-system -o yaml | grep metricsBindAddress

echo ""
echo "=== kube-proxy設定修正（metricsBindAddress修正） ==="
# 現在の設定をバックアップ
kubectl get configmap kube-proxy -n kube-system -o yaml > kube-proxy-backup.yaml
echo "✅ 設定バックアップ完了: kube-proxy-backup.yaml"

# 設定ファイルを一時的にダウンロード
kubectl get configmap kube-proxy -n kube-system -o yaml > kube-proxy-temp.yaml

# metricsBindAddressを修正
sed -i 's/metricsBindAddress: 127\.0\.0\.1:10249/metricsBindAddress: 0.0.0.0:10249/g' kube-proxy-temp.yaml

# 修正された設定を適用
kubectl apply -f kube-proxy-temp.yaml

echo ""
echo "=== kube-proxy DaemonSet再起動 ==="
kubectl rollout restart daemonset/kube-proxy -n kube-system

echo ""
echo "=== 再起動完了待ち ==="
kubectl rollout status daemonset/kube-proxy -n kube-system

echo ""
echo "=== 設定変更確認 ==="
sleep 30
kubectl get configmap kube-proxy -n kube-system -o yaml | grep metricsBindAddress

echo ""
echo "=== メトリクスポート確認 ==="
# masterノードでテスト
echo "Master node (172.16.100.14) テスト:"
curl -s --connect-timeout 5 http://172.16.100.14:10249/metrics | head -3
kubectl get servicemonitor -n monitoring | grep kube-proxy

echo ""
echo "✅ kube-proxy設定修正完了"
echo "📋 次のステップ: 監視システム構築を継続してください"
