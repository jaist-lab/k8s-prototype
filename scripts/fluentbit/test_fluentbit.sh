#!/bin/bash

# FluentBit Pod のログ確認
kubectl logs -n kube-system -l k8s-app=fluent-bit -f --max-log-requests=10

# 特定の Pod のログ確認
kubectl logs -n kube-system daemonset/fluent-bit -f --max-log-requests=10

# FluentBit のメトリクス確認
kubectl port-forward -n kube-system svc/fluent-bit 2020:2020 &
curl http://localhost:2020/api/v1/metrics/prometheus
