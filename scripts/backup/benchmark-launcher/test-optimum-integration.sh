#!/bin/bash

set -e

# BuildKit環境変数設定（重要）
export BUILDKIT_HOST=tcp://127.0.0.1:1234

echo "=== PyTorch Job Launcher & Optimum Benchmark Integration Test ==="

# BuildKit動作確認
echo "0. BuildKit接続確認..."
if ! buildctl debug workers > /dev/null 2>&1; then
    echo "Error: BuildKit not working. Check 'sudo systemctl status buildkit'"
    exit 1
fi
echo "✓ BuildKit connection successful"

# 基本的な健全性確認
echo "1. システム健全性確認..."
kubectl get pods -n ml-training
kubectl get pods -n ml-benchmark
kubectl get pods -n kubeflow | grep training-operator

# API健全性確認
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
echo "2. API健全性確認..."
curl -f http://${NODE_IP}:30880/health || exit 1
curl -f http://${NODE_IP}:30880/api/gpu-status || exit 1
curl -f http://${NODE_IP}:30880/api/benchmark-templates || exit 1

echo "✓ All API endpoints working"

# 簡単なベンチマークテスト
echo "3. サンプルベンチマークジョブ実行..."
cat > test-benchmark.yaml << 'EOB'
apiVersion: batch/v1
kind: Job
metadata:
  name: test-optimum-benchmark
  namespace: ml-benchmark
spec:
  template:
    spec:
      serviceAccountName: optimum-benchmark
      tolerations:
      - key: dedicated
        operator: Equal
        value: gpu-compute
        effect: NoSchedule
      restartPolicy: Never
      containers:
      - name: benchmark
        image: localhost:5000/optimum-benchmark:v1.0
        command: ["python", "/workspace/scripts/run_benchmark.py"]
        args: ["/configs/llm-inference-benchmark.yaml", "/results"]
        env:
        - name: MODEL_NAME
          value: "microsoft/DialoGPT-medium"
        - name: CUDA_VISIBLE_DEVICES
          value: "0"
        resources:
          requests:
            nvidia.com/gpu: 1
          limits:
            nvidia.com/gpu: 1
        volumeMounts:
        - name: benchmark-configs
          mountPath: /configs
        - name: benchmark-results
          mountPath: /results
        - name: model-cache
          mountPath: /root/.cache
      volumes:
      - name: benchmark-configs
        configMap:
          name: optimum-benchmark-configs
      - name: benchmark-results
        persistentVolumeClaim:
          claimName: benchmark-results-pvc
      - name: model-cache
        persistentVolumeClaim:
          claimName: model-cache-pvc
EOB

kubectl apply -f test-benchmark.yaml

# ジョブ完了待機
echo "4. ベンチマークジョブ完了待機..."
kubectl wait --for=condition=complete job/test-optimum-benchmark -n ml-benchmark --timeout=600s

# ログ確認
echo "5. ベンチマーク結果確認..."
kubectl logs job/test-optimum-benchmark -n ml-benchmark

# containerdでのイメージ確認
echo "6. ビルドイメージ確認..."
sudo ctr images list | grep -E "(optimum-benchmark|pytorch-job)" || echo "Warning: Images not found locally"

# クリーンアップ
kubectl delete -f test-benchmark.yaml

echo "=== テスト完了 ==="
echo "Web UI: http://${NODE_IP}:30880"
echo "Grafana: http://${NODE_IP}:32000"
echo "Prometheus: http://${NODE_IP}:32090"
