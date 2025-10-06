#!/bin/bash

echo "=== Kubernetes Cluster Health Check ==="
kubectl cluster-info
kubectl get nodes -o wide
kubectl get pods -n kube-system | grep -E "(coredns|calico)"

echo -e "\n=== DNS Resolution Test ==="
kubectl run dns-check --image=busybox:1.35 --restart=Never --rm -i --timeout=60s \
  -- nslookup kubernetes.default.svc.cluster.local

echo "=== Required Tools Check ==="
kubectl version --client
helm version
which curl || echo "curl not found - please install curl"
which openssl || echo "openssl not found - please install openssl"
