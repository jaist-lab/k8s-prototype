#!/bin/bash
# fix-pod-placement.sh

echo "🔧 Deployment Node Selector設定開始..."

# metrics-server
echo "  修正中: metrics-server"
kubectl patch deployment metrics-server -n kube-system -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'

# local-path-provisioner
echo "  修正中: local-path-provisioner"
kubectl patch deployment local-path-provisioner -n local-path-storage -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'

# cert-manager
echo "  修正中: cert-manager"
kubectl patch deployment cert-manager -n cert-manager -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'
kubectl patch deployment cert-manager-cainjector -n cert-manager -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'
kubectl patch deployment cert-manager-webhook -n cert-manager -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'

# dashboard
echo "  修正中: dashboard"
kubectl patch deployment kubernetes-dashboard -n kube-system -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'
kubectl patch deployment kubernetes-metrics-scraper -n kube-system -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'

# ingress-nginx
echo "  修正中: ingress-nginx"
kubectl patch daemonset ingress-nginx-controller -n ingress-nginx -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'

# coredns等のシステムコンポーネント
echo "  修正中: システムコンポーネント"
kubectl patch deployment calico-kube-controllers -n kube-system -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'
kubectl patch deployment coredns -n kube-system -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'
kubectl patch deployment dns-autoscaler -n kube-system -p '{"spec":{"template":{"spec":{"nodeSelector":{"workload-type":"monitoring-control"}}}}}'

# GPU専用ノードTaint設定
echo "🔒 GPU専用ノードTaint設定..."
kubectl taint node dlcsv1 dedicated=gpu-compute:NoSchedule --overwrite
kubectl taint node dlcsv2 dedicated=gpu-compute:NoSchedule --overwrite

echo "✅ 設定完了！"
echo ""
echo "📊 確認コマンド:"
echo "kubectl get pods --all-namespaces -o wide | grep -E '(dlcsv1|dlcsv2)' | grep -v -E '(calico-node|kube-proxy)'"
