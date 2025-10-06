#!/bin/bash
# K8s Master Node Disk Cleanup Script
# 環境: Ubuntu 24.04.2 LTS, containerd v2.0.5

LOG_FILE="/var/log/k8s-master-cleanup.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

echo "[$TIMESTAMP] Master node cleanup started" | sudo tee -a $LOG_FILE

# 事前ディスク使用量記録
echo "[$TIMESTAMP] Disk usage before cleanup:" | sudo tee -a $LOG_FILE
df -h | grep "ubuntu--lv" | sudo tee -a $LOG_FILE

# 1. systemd journal ログ制限（Master特有の大量ログ対策）
echo "[$TIMESTAMP] Cleaning systemd journal logs..." | sudo tee -a $LOG_FILE
sudo journalctl --vacuum-size=200M --vacuum-time=7d 2>&1 | sudo tee -a $LOG_FILE

# 2. K8s APIサーバー・etcdログ制限
echo "[$TIMESTAMP] Cleaning Kubernetes control plane logs..." | sudo tee -a $LOG_FILE
sudo find /var/log -name "*apiserver*" -type f -mtime +7 -delete 2>/dev/null
sudo find /var/log -name "*etcd*" -type f -mtime +7 -delete 2>/dev/null
sudo find /var/log -name "*controller-manager*" -type f -mtime +7 -delete 2>/dev/null
sudo find /var/log -name "*scheduler*" -type f -mtime +7 -delete 2>/dev/null

# 3. 古いsyslogファイル削除
echo "[$TIMESTAMP] Cleaning syslog files..." | sudo tee -a $LOG_FILE
sudo rm -f /var/log/syslog.*.gz 2>/dev/null
sudo find /var/log -name "syslog.[3-9]" -delete 2>/dev/null

# 4. containerd クリーンアップ
echo "[$TIMESTAMP] Cleaning containerd images and containers..." | sudo tee -a $LOG_FILE
# 未使用イメージ削除（最新20個は保持）
UNUSED_IMAGES=$(sudo ctr -n k8s.io images ls -q | tail -n +21)
if [ ! -z "$UNUSED_IMAGES" ]; then
    echo "$UNUSED_IMAGES" | xargs sudo ctr -n k8s.io images rm 2>/dev/null || true
fi

# 停止済みコンテナ削除（最新10個は保持）
STOPPED_CONTAINERS=$(sudo ctr -n k8s.io containers ls -q | tail -n +11)
if [ ! -z "$STOPPED_CONTAINERS" ]; then
    echo "$STOPPED_CONTAINERS" | xargs sudo ctr -n k8s.io containers rm 2>/dev/null || true
fi

# 5. Pod ログクリーンアップ
echo "[$TIMESTAMP] Cleaning pod logs..." | sudo tee -a $LOG_FILE
sudo find /var/log/pods -type f -name "*.log" -mtime +3 -delete 2>/dev/null
sudo find /var/lib/containerd -name "*.log" -mtime +3 -delete 2>/dev/null

# 6. 一時ファイルクリーンアップ
echo "[$TIMESTAMP] Cleaning temporary files..." | sudo tee -a $LOG_FILE
sudo find /tmp -type f -mtime +2 -delete 2>/dev/null
sudo find /var/tmp -type f -mtime +2 -delete 2>/dev/null

# 7. APTキャッシュクリーンアップ
echo "[$TIMESTAMP] Cleaning APT cache..." | sudo tee -a $LOG_FILE
sudo apt-get clean 2>&1 | sudo tee -a $LOG_FILE
sudo apt-get autoremove -y 2>&1 | sudo tee -a $LOG_FILE

# 事後ディスク使用量記録
echo "[$TIMESTAMP] Disk usage after cleanup:" | sudo tee -a $LOG_FILE
df -h | grep "ubuntu--lv" | sudo tee -a $LOG_FILE

# ノード状態確認
echo "[$TIMESTAMP] Node condition check:" | sudo tee -a $LOG_FILE
kubectl get node master -o jsonpath='{.status.conditions[?(@.type=="DiskPressure")]}' 2>/dev/null | sudo tee -a $LOG_FILE || echo "kubectl unavailable" | sudo tee -a $LOG_FILE

echo "[$TIMESTAMP] Master node cleanup completed" | sudo tee -a $LOG_FILE
echo "----------------------------------------" | sudo tee -a $LOG_FILE
