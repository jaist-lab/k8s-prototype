#!/bin/bash
# 軽量GPUテスト

echo "🧪 軽量GPUテスト実行"
echo "=================="

echo "=== 1. 直接nvidia-smi実行テスト ==="
echo "dlcsv1でのnvidia-smi実行:"
ssh jaist-lab@172.16.100.31 "nvidia-smi --query-gpu=name,memory.total,utilization.gpu --format=csv"

echo ""
echo "dlcsv2でのnvidia-smi実行:"
ssh jaist-lab@172.16.100.32 "nvidia-smi --query-gpu=name,memory.total,utilization.gpu --format=csv"

echo ""
echo "=== 2. busyboxベースの軽量テスト ==="
cat << 'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: gpu-busybox-test
  namespace: default
spec:
  restartPolicy: Never
  containers:
  - name: test
    image: busybox:1.35
    command: ["sh", "-c"]
    args: 
    - |
      echo "=== GPU Environment Test ==="
      echo "Node: $(uname -n)"
      echo "GPU Request Successful!"
      printenv | grep -i gpu || echo "No GPU env vars (expected)"
      ls -la /dev/nv* 2>/dev/null || echo "No /dev/nv* devices visible (expected in busybox)"
      echo "=== Test Complete ==="
      sleep 5
    resources:
      limits:
        nvidia.com/gpu: 1
EOF

echo "軽量テストPod起動中..."
sleep 15

echo ""
echo "=== テスト結果確認 ==="
kubectl get pod gpu-busybox-test -o wide
echo ""
echo "テストログ:"
kubectl logs gpu-busybox-test 2>/dev/null || echo "ログ待機中..."

echo ""
echo "=== 3. GPU Resourceクォータ確認 ==="
echo "現在のGPU使用状況:"
kubectl describe nodes dlcsv1 dlcsv2 | grep -A 5 -B 5 "nvidia.com/gpu"

echo ""
echo "=== 4. DCGM Exporterメトリクス確認 ==="
echo "GPU使用率メトリクス（サンプル）:"
kubectl exec -n gpu-operator $(kubectl get pods -n gpu-operator -l app=nvidia-dcgm-exporter -o name | head -1 | cut -d/ -f2) -- curl -s localhost:9400/metrics 2>/dev/null | grep "DCGM_FI_DEV_GPU_UTIL" | head -5 || echo "メトリクス取得待機中"

# クリーンアップ
sleep 10
kubectl delete pod gpu-busybox-test --ignore-not-found=true

echo ""
echo "✅ 軽量GPUテスト完了"