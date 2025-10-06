# Taint関連トラブルシューティング

# 1. Pod状態確認
echo "=== Pod状態確認 ==="
kubectl get pods -n optimum-benchmark -o wide

# 2. Pending状態の原因確認
echo -e "\n=== Pending理由確認 ==="
kubectl describe pods -n optimum-benchmark | grep -A 10 Events

# 3. ノードのTaint状態確認
echo -e "\n=== ノードTaint確認 ==="
kubectl get nodes -o json | jq '.items[] | {name: .metadata.name, taints: .spec.taints}'

# 4. PodのToleration確認
echo -e "\n=== PodのToleration確認 ==="
kubectl get pods -n optimum-benchmark -o yaml | grep -A 10 tolerations

# 5. GPUリソース確認
echo -e "\n=== GPUリソース確認 ==="
kubectl describe nodes dlcsv1 dlcsv2 | grep -A 5 -B 5 "nvidia.com/gpu"

# 6. GPU Operatorの状態確認
echo -e "\n=== GPU Operator状態確認 ==="
kubectl get pods -n gpu-operator

# 7. 手動Pod作成テスト（Taint対応確認用）
cat << EOF | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: gpu-taint-test
  namespace: optimum-benchmark
spec:
  restartPolicy: Never
  nodeSelector:
    nvidia.com/gpu.count: "4"
  tolerations:
  - key: dedicated
    operator: Equal
    value: gpu-compute
    effect: NoSchedule
  containers:
  - name: gpu-test
    image: nvidia/cuda:11.8-runtime-ubuntu20.04
    command: ["nvidia-smi"]
    resources:
      limits:
        nvidia.com/gpu: 1
EOF

echo -e "\n=== テストPod確認 ==="
kubectl get pod gpu-taint-test -n optimum-benchmark
kubectl logs gpu-taint-test -n optimum-benchmark

# 8. テストPod削除
kubectl delete pod gpu-taint-test -n optimum-benchmark