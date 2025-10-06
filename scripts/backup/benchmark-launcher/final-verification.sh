#!/bin/bash

echo "=== PyTorch Job Launcher & Optimum Benchmark 最終確認 ==="

# BuildKit環境確認
echo "=== BuildKit/containerd環境確認 ==="
echo "BuildKit Host: $BUILDKIT_HOST"
buildctl debug workers
sudo ctr version
echo ""

# システム全体確認
echo "=== システム全体確認 ==="
echo "Kubernetes Nodes:"
kubectl get nodes -o wide

echo ""
echo "ML Training Namespace:"
kubectl get pods -n ml-training

echo ""
echo "ML Benchmark Namespace:"
kubectl get pods -n ml-benchmark  

echo ""
echo "Kubeflow Training Operator:"
kubectl get pods -n kubeflow | grep training-operator

# Services確認
echo ""
echo "=== Services確認 ==="
kubectl get services -n ml-training
kubectl get services -n ml-benchmark

# GPU ノード確認
echo ""
echo "=== GPU Nodes確認 ==="
kubectl get nodes -l 'kubernetes.io/hostname in (dlcsv1,dlcsv2)' -o wide

# ConfigMaps確認
echo ""
echo "=== ConfigMaps確認 ==="
kubectl get configmaps -n ml-benchmark optimum-benchmark-configs
kubectl get configmaps -n ml-training frontend-nginx-config

# PVC確認
echo ""
echo "=== Storage確認 ==="
kubectl get pvc -n ml-training
kubectl get pvc -n ml-benchmark

echo ""
echo "=== アクセス情報 ==="
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
echo "Web UI: http://${NODE_IP}:30880"
echo "API Health: http://${NODE_IP}:30880/health"
echo "GPU Status: http://${NODE_IP}:30880/api/gpu-status"
echo "Benchmark Templates: http://${NODE_IP}:30880/api/benchmark-templates"
echo "API Documentation: http://${NODE_IP}:30880/docs"
echo ""
echo "既存監視システム:"
echo "Prometheus: http://${NODE_IP}:32090"
echo "Grafana: http://${NODE_IP}:32000"

# 最終的な API テスト
echo ""
echo "=== API最終テスト ==="
echo "Testing Health endpoint..."
if curl -s -f http://${NODE_IP}:30880/health > /dev/null; then
    echo "✓ Health API working"
else
    echo "✗ Health API failed"
fi

echo "Testing GPU Status endpoint..."
if curl -s -f http://${NODE_IP}:30880/api/gpu-status > /dev/null; then
    echo "✓ GPU Status API working"
else
    echo "✗ GPU Status API failed"
fi

echo "Testing Benchmark Templates endpoint..."
if curl -s -f http://${NODE_IP}:30880/api/benchmark-templates > /dev/null; then
    echo "✓ Benchmark Templates API working"
else
    echo "✗ Benchmark Templates API failed"
fi

# 統合テスト実行確認
echo ""
echo "=== 統合テスト実行 ==="
echo "統合テストを実行しますか？ (y/N)"
read -r response
if [[ "$response" =~ ^[Yy]$ ]]; then
    ./test-optimum-integration.sh
fi

echo ""
echo "=== 最終確認完了 ==="
echo ""
echo "🎉 PyTorch Job Launcher & Optimum Benchmark 構築完了！"
echo ""
echo "主要機能:"
echo "✅ PyTorchJob + Optimum Benchmark 統合実行"
echo "✅ 包括的性能測定（レイテンシ/スループット/メモリ/エネルギー）"
echo "✅ 複数ベンチマークテンプレート対応"
echo "✅ リアルタイム結果表示"
echo "✅ 既存監視システム統合"
echo "✅ H100 NVL × 4GPU環境最適化"
echo ""
echo "Web UI機能:"
echo "- Training Jobs タブ: 従来のPyTorchJob管理"
echo "- Benchmarks タブ: Optimum Benchmark実行・管理"
echo "- Monitoring タブ: GPU状況・システム監視"
