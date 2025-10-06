#!/bin/bash
# Cleanup Metrics Exporter for Prometheus
# 各ノードのクリーンアップ実行時にメトリクスを出力

LOG_FILE="/var/log/k8s-cleanup-metrics.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
NODE_NAME=$(hostname)
EPOCH_TIME=$(date +%s)

# メトリクス出力関数
output_metrics() {
    local metric_name=$1
    local value=$2
    local labels=$3
    
    echo "# HELP $metric_name Kubernetes node cleanup metrics" >> $LOG_FILE
    echo "# TYPE $metric_name gauge" >> $LOG_FILE
    echo "${metric_name}{node=\"$NODE_NAME\",$labels} $value $EPOCH_TIME" >> $LOG_FILE
}

# ディスク使用量メトリクス
DISK_USAGE=$(df / | awk 'NR==2 {print $5}' | sed 's/%//')
output_metrics "k8s_node_disk_usage_percent" "$DISK_USAGE" "device=\"/\""

# ディスク空き容量（GB）
DISK_AVAIL_GB=$(df / | awk 'NR==2 {print int($4/1024/1024)}')
output_metrics "k8s_node_disk_available_gb" "$DISK_AVAIL_GB" "device=\"/\""

# containerdイメージ数
CONTAINERD_IMAGES=$(sudo ctr -n k8s.io images ls -q 2>/dev/null | wc -l)
output_metrics "k8s_node_containerd_images_total" "$CONTAINERD_IMAGES" "namespace=\"k8s.io\""

# 実行中コンテナ数
RUNNING_CONTAINERS=$(sudo ctr -n k8s.io containers ls -q 2>/dev/null | wc -l)
output_metrics "k8s_node_containers_running_total" "$RUNNING_CONTAINERS" "namespace=\"k8s.io\""

# ログディレクトリサイズ（MB）
LOG_SIZE_MB=$(sudo du -sm /var/log 2>/dev/null | cut -f1)
output_metrics "k8s_node_logs_size_mb" "$LOG_SIZE_MB" "path=\"/var/log\""

# Pod ログサイズ（MB）
POD_LOG_SIZE_MB=$(sudo du -sm /var/log/pods 2>/dev/null | cut -f1)
output_metrics "k8s_node_pod_logs_size_mb" "$POD_LOG_SIZE_MB" "path=\"/var/log/pods\""

# クリーンアップ実行回数（今日）
TODAY=$(date +%Y-%m-%d)
CLEANUP_COUNT=$(grep "$TODAY" /var/log/k8s-*-cleanup.log 2>/dev/null | grep "cleanup completed" | wc -l)
output_metrics "k8s_node_cleanup_runs_today" "$CLEANUP_COUNT" "date=\"$TODAY\""

# GPU固有メトリクス（GPU nodeの場合）
if command -v nvidia-smi &> /dev/null; then
    GPU_COUNT=$(nvidia-smi -L 2>/dev/null | wc -l)
    output_metrics "k8s_node_gpu_count" "$GPU_COUNT" "type=\"nvidia\""
    
    # GPU利用率平均
    GPU_UTIL=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | awk '{sum+=$1} END {print int(sum/NR)}')
    output_metrics "k8s_node_gpu_utilization_percent" "$GPU_UTIL" "type=\"nvidia\""
fi

echo "[$TIMESTAMP] Metrics exported to $LOG_FILE" | sudo tee -a /var/log/k8s-cleanup-main.log
