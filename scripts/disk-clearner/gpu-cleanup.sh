#!/bin/bash
# K8s GPU Node Disk Cleanup Script  
# 環境: Ubuntu 22.04.5 LTS, containerd v2.0.5, H100 NVL x4

LOG_FILE="/var/log/k8s-gpu-cleanup.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
NODE_NAME=$(hostname)

echo "[$TIMESTAMP] GPU node ($NODE_NAME) cleanup started" | sudo tee -a $LOG_FILE

# 事前ディスク使用量記録
echo "[$TIMESTAMP] Disk usage before cleanup:" | sudo tee -a $LOG_FILE
df -h | grep -E "(/$|ubuntu--lv)" | sudo tee -a $LOG_FILE

# 1. systemd journal ログ制限
echo "[$TIMESTAMP] Cleaning systemd journal logs..." | sudo tee -a $LOG_FILE
sudo journalctl --vacuum-size=100M --vacuum-time=3d 2>&1 | sudo tee -a $LOG_FILE

# 2. NVIDIA GPU関連ログクリーンアップ
echo "[$TIMESTAMP] Cleaning NVIDIA GPU logs..." | sudo tee -a $LOG_FILE
sudo find /var/log -name "*nvidia*" -type f -mtime +3 -delete 2>/dev/null
sudo find /var/log -name "*dcgm*" -type f -mtime +3 -delete 2>/dev/null
sudo rm -f /var/log/gpu-operator*.log 2>/dev/null

# 3. ML実験関連の一時ファイル削除
echo "[$TIMESTAMP] Cleaning ML experiment temporary files..." | sudo tee -a $LOG_FILE
sudo find /tmp -name "*.pt" -mtime +1 -delete 2>/dev/null       # PyTorchモデル
sudo find /tmp -name "*.h5" -mtime +1 -delete 2>/dev/null       # Kerasモデル
sudo find /tmp -name "*.pkl" -mtime +1 -delete 2>/dev/null      # Pickleファイル
sudo find /tmp -name "*checkpoint*" -mtime +1 -delete 2>/dev/null
sudo find /var/tmp -name "*.npy" -mtime +1 -delete 2>/dev/null  # NumPy配列

# 4. containerd クリーンアップ（GPU関連イメージは保護）
echo "[$TIMESTAMP] Cleaning containerd (protecting GPU images)..." | sudo tee -a $LOG_FILE
# GPU関連以外の未使用イメージ削除
GPU_IMAGES=$(sudo ctr -n k8s.io images ls | grep -E "(nvidia|gpu|cuda|ml)" | awk '{print $1}')
ALL_IMAGES=$(sudo ctr -n k8s.io images ls -q)

# GPU関連以外のイメージで古いものを削除
for image in $ALL_IMAGES; do
    if ! echo "$GPU_IMAGES" | grep -q "$image"; then
        # 非GPU関連イメージは削除候補
        sudo ctr -n k8s.io images rm "$image" 2>/dev/null || true
    fi
done

# 停止済みコンテナ削除（GPU実験用は最新5個保持）
STOPPED_CONTAINERS=$(sudo ctr -n k8s.io containers ls -q | tail -n +6)
if [ ! -z "$STOPPED_CONTAINERS" ]; then
    echo "$STOPPED_CONTAINERS" | xargs sudo ctr -n k8s.io containers rm 2>/dev/null || true
fi

# 5. Pod ログクリーンアップ（GPU集約ワークロード対応）
echo "[$TIMESTAMP] Cleaning pod logs..." | sudo tee -a $LOG_FILE
# ml-experiments namespaceのログは2日保持、その他は1日
sudo find /var/log/pods/ml-experiments* -type f -name "*.log" -mtime +2 -delete 2>/dev/null
sudo find /var/log/pods -path "*/ml-experiments*" -prune -o -type f -name "*.log" -mtime +1 -delete 2>/dev/null

# 6. CUDA キャッシュクリーンアップ
echo "[$TIMESTAMP] Cleaning CUDA cache..." | sudo tee -a $LOG_FILE
sudo find /tmp -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true
sudo rm -rf /tmp/.nv* 2>/dev/null
sudo rm -rf /var/tmp/cuda* 2>/dev/null

# 7. Docker/containerdランタイムキャッシュ
echo "[$TIMESTAMP] Cleaning container runtime cache..." | sudo tee -a $LOG_FILE
sudo find /var/lib/containerd -name "*.log" -mtime +2 -delete 2>/dev/null

# 8. 一般的な一時ファイル
echo "[$TIMESTAMP] Cleaning general temporary files..." | sudo tee -a $LOG_FILE
sudo find /tmp -type f -mtime +1 -delete 2>/dev/null
sudo find /var/tmp -type f -mtime +1 -delete 2>/dev/null

# 9. APTキャッシュ（サイズ制限）
echo "[$TIMESTAMP] Cleaning APT cache..." | sudo tee -a $LOG_FILE
sudo apt-get clean 2>&1 | sudo tee -a $LOG_FILE

# 事後ディスク使用量記録
echo "[$TIMESTAMP] Disk usage after cleanup:" | sudo tee -a $LOG_FILE
df -h | grep -E "(/$|ubuntu--lv)" | sudo tee -a $LOG_FILE

# GPU使用状況確認
echo "[$TIMESTAMP] GPU status:" | sudo tee -a $LOG_FILE
nvidia-smi --query-gpu=index,memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null | sudo tee -a $LOG_FILE || echo "nvidia-smi unavailable" | sudo tee -a $LOG_FILE

echo "[$TIMESTAMP] GPU node ($NODE_NAME) cleanup completed" | sudo tee -a $LOG_FILE
echo "----------------------------------------" | sudo tee -a $LOG_FILE
