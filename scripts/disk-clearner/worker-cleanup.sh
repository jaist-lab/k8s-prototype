#!/bin/bash
# K8s CPU Worker Node Disk Cleanup Script
# 環境: Ubuntu 24.04.3 LTS, containerd v2.0.5, 監視システム配置ノード

LOG_FILE="/var/log/k8s-worker-cleanup.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
NODE_NAME=$(hostname)

echo "[$TIMESTAMP] Worker node ($NODE_NAME) cleanup started" | sudo tee -a $LOG_FILE

# 事前ディスク使用量記録
echo "[$TIMESTAMP] Disk usage before cleanup:" | sudo tee -a $LOG_FILE
df -h | grep -E "(/$|ubuntu--lv)" | sudo tee -a $LOG_FILE

# 1. systemd journal ログ制限
echo "[$TIMESTAMP] Cleaning systemd journal logs..." | sudo tee -a $LOG_FILE
sudo journalctl --vacuum-size=150M --vacuum-time=5d 2>&1 | sudo tee -a $LOG_FILE

# 2. 監視システム関連ログクリーンアップ
echo "[$TIMESTAMP] Cleaning monitoring system logs..." | sudo tee -a $LOG_FILE
sudo find /var/log -name "*prometheus*" -type f -mtime +5 -delete 2>/dev/null
sudo find /var/log -name "*grafana*" -type f -mtime +5 -delete 2>/dev/null
sudo find /var/log -name "*alertmanager*" -type f -mtime +5 -delete 2>/dev/null
sudo find /var/log -name "*node-exporter*" -type f -mtime +7 -delete 2>/dev/null

# 3. ArgoCD関連ログ（設計上7日保存）
echo "[$TIMESTAMP] Cleaning ArgoCD logs..." | sudo tee -a $LOG_FILE
sudo find /var/log -name "*argocd*" -type f -mtime +7 -delete 2>/dev/null
sudo find /var/log -name "*argo*" -type f -mtime +7 -delete 2>/dev/null

# 4. Cert-Manager, Ingress関連
echo "[$TIMESTAMP] Cleaning cert-manager and ingress logs..." | sudo tee -a $LOG_FILE
sudo find /var/log -name "*cert-manager*" -type f -mtime +7 -delete 2>/dev/null
sudo find /var/log -name "*ingress*" -type f -mtime +7 -delete 2>/dev/null
sudo find /var/log -name "*nginx*" -type f -mtime +5 -delete 2>/dev/null

# 5. 古いsyslogファイル削除
echo "[$TIMESTAMP] Cleaning syslog files..." | sudo tee -a $LOG_FILE
sudo rm -f /var/log/syslog.*.gz 2>/dev/null
sudo find /var/log -name "syslog.[2-9]" -delete 2>/dev/null

# 6. containerd クリーンアップ（監視・管理系イメージは保護）
echo "[$TIMESTAMP] Cleaning containerd..." | sudo tee -a $LOG_FILE
# 監視・管理系イメージを保護
PROTECTED_IMAGES=$(sudo ctr -n k8s.io images ls | grep -E "(prometheus|grafana|alertmanager|argocd|cert-manager|nginx)" | awk '{print $1}')
ALL_IMAGES=$(sudo ctr -n k8s.io images ls -q)

# 保護対象外の古いイメージを削除（最新15個は保持）
DELETABLE_IMAGES=$(sudo ctr -n k8s.io images ls -q | tail -n +16)
for image in $DELETABLE_IMAGES; do
    if ! echo "$PROTECTED_IMAGES" | grep -q "$image"; then
        sudo ctr -n k8s.io images rm "$image" 2>/dev/null || true
    fi
done

# 停止済みコンテナ削除（最新10個は保持）
STOPPED_CONTAINERS=$(sudo ctr -n k8s.io containers ls -q | tail -n +11)
if [ ! -z "$STOPPED_CONTAINERS" ]; then
    echo "$STOPPED_CONTAINERS" | xargs sudo ctr -n k8s.io containers rm 2>/dev/null || true
fi

# 7. Pod ログクリーンアップ（namespace別保持期間）
echo "[$TIMESTAMP] Cleaning pod logs..." | sudo tee -a $LOG_FILE
# monitoring namespace: 7日保持
sudo find /var/log/pods/monitoring* -type f -name "*.log" -mtime +7 -delete 2>/dev/null
# argocd namespace: 5日保持  
sudo find /var/log/pods/argocd* -type f -name "*.log" -mtime +5 -delete 2>/dev/null
# kube-system: 3日保持
sudo find /var/log/pods/kube-system* -type f -name "*.log" -mtime +3 -delete 2>/dev/null
# その他: 2日保持
sudo find /var/log/pods -path "*/monitoring*" -prune -o -path "*/argocd*" -prune -o -path "*/kube-system*" -prune -o -type f -name "*.log" -mtime +2 -delete 2>/dev/null

# 8. local-path-storage関連クリーンアップ
echo "[$TIMESTAMP] Cleaning local-path-storage..." | sudo tee -a $LOG_FILE
# 削除されたPVのデータクリーンアップ
sudo find /opt/local-path-provisioner -type d -empty -delete 2>/dev/null || true

# 9. 一時ファイルクリーンアップ
echo "[$TIMESTAMP] Cleaning temporary files..." | sudo tee -a $LOG_FILE
sudo find /tmp -type f -mtime +2 -delete 2>/dev/null
sudo find /var/tmp -type f -mtime +2 -delete 2>/dev/null

# 10. APTキャッシュクリーンアップ
echo "[$TIMESTAMP] Cleaning APT cache..." | sudo tee -a $LOG_FILE
sudo apt-get clean 2>&1 | sudo tee -a $LOG_FILE
sudo apt-get autoremove -y 2>&1 | sudo tee -a $LOG_FILE

# 事後ディスク使用量記録
echo "[$TIMESTAMP] Disk usage after cleanup:" | sudo tee -a $LOG_FILE
df -h | grep -E "(/$|ubuntu--lv)" | sudo tee -a $LOG_FILE

# 監視システムのヘルス確認
echo "[$TIMESTAMP] Monitoring system health:" | sudo tee -a $LOG_FILE
systemctl is-active prometheus node-exporter 2>/dev/null | sudo tee -a $LOG_FILE || echo "Monitoring services status unknown" | sudo tee -a $LOG_FILE

echo "[$TIMESTAMP] Worker node ($NODE_NAME) cleanup completed" | sudo tee -a $LOG_FILE
echo "----------------------------------------" | sudo tee -a $LOG_FILE
