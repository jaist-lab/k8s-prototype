#!/bin/bash
#!/bin/bash
# DaemonSet修正スクリプト（実証済み）

echo "🔧 GPU Operator DaemonSet修正開始"
echo "================================="

# NVIDIA Driver DaemonSet修正
echo "1. NVIDIA Driver DaemonSet修正中..."
kubectl patch daemonset nvidia-driver-daemonset -n gpu-operator -p '{
  "spec": {
    "template": {
      "spec": {
        "nodeSelector": {"workload-type": "gpu-compute"},
        "tolerations": [
          {"key": "dedicated", "operator": "Equal", "value": "gpu-compute", "effect": "NoSchedule"},
          {"key": "nvidia.com/gpu", "operator": "Exists", "effect": "NoSchedule"}
        ]
      }
    }
  }
}'

# NVIDIA Device Plugin DaemonSet修正
echo "2. NVIDIA Device Plugin DaemonSet修正中..."
kubectl patch daemonset nvidia-device-plugin-daemonset -n gpu-operator -p '{
  "spec": {
    "template": {
      "spec": {
        "nodeSelector": {"workload-type": "gpu-compute"},
        "tolerations": [
          {"key": "dedicated", "operator": "Equal", "value": "gpu-compute", "effect": "NoSchedule"},
          {"key": "nvidia.com/gpu", "operator": "Exists", "effect": "NoSchedule"}
        ]
      }
    }
  }
}'

# Container Toolkit DaemonSet修正
echo "3. Container Toolkit DaemonSet修正中..."
kubectl patch daemonset nvidia-container-toolkit-daemonset -n gpu-operator -p '{
  "spec": {
    "template": {
      "spec": {
        "nodeSelector": {"workload-type": "gpu-compute"},
        "tolerations": [
          {"key": "dedicated", "operator": "Equal", "value": "gpu-compute", "effect": "NoSchedule"}
        ]
      }
    }
  }
}'

# GPU Feature Discovery DaemonSet修正
echo "4. GPU Feature Discovery DaemonSet修正中..."
kubectl patch daemonset gpu-feature-discovery -n gpu-operator -p '{
  "spec": {
    "template": {
      "spec": {
        "nodeSelector": {"workload-type": "gpu-compute"},
        "tolerations": [
          {"key": "dedicated", "operator": "Equal", "value": "gpu-compute", "effect": "NoSchedule"}
        ]
      }
    }
  }
}'

echo ""
echo "✅ DaemonSet修正完了"

# 30秒待機してPod起動確認
echo "30秒待機してからPod状況確認..."
sleep 30

echo ""
echo "📊 修正後の状況確認:"
kubectl get daemonsets -n gpu-operator
echo ""
kubectl get pods -n gpu-operator -o wide
