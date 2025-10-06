# Optimum-Benchmark Kubernetes構築手順書

## 概要

Optimum-Benchmarkは、Transformers、Timm、PEFT、Diffusers、Sentence-Transformersのベンチマークを実行する統合ユーティリティで、Optimumのハードウェア最適化と量子化スキームを完全サポートしています。本手順書では、Kubernetes環境でOptimum-Benchmarkを構築・運用する方法を説明します。

### 主要機能
- レイテンシ、スループット、メモリ使用量、エネルギー消費量の測定
- 複数バックエンド対応（PyTorch、ONNX、TensorRT、vLLM等）
- GPUアクセラレーション（CUDA、ROCm）対応
- モデル最適化・量子化スキーム比較

## 前提条件

### インフラ要件
- Kubernetesクラスター (v1.24以上)
- GPU対応ノード (NVIDIA GPU推奨)
- GPU Operator導入済み
- 十分なストレージ容量 (100GB以上)

### 必要なツール
- kubectl CLI
- Docker
- Helm (推奨)

## アーキテクチャ概要

```
┌─────────────────────────────────────────────┐
│             Kubernetes Cluster             │
├─────────────────────────────────────────────┤
│  ┌──────────────────┐  ┌──────────────────┐ │
│  │ Benchmark Jobs   │  │   Web Dashboard  │ │
│  │ (GPU Workloads)  │  │   (Results UI)   │ │
│  └──────────────────┘  └──────────────────┘ │
│  ┌──────────────────┐  ┌──────────────────┐ │
│  │ Model Storage    │  │  Results Storage │ │
│  │ (PVC/S3)        │  │  (Prometheus/DB) │ │
│  └──────────────────┘  └──────────────────┘ │
└─────────────────────────────────────────────┘
```

## 1. Namespace作成

### namespace.yaml
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: ml-benchmark
  labels:
    name: ml-benchmark
    app: optimum-benchmark
```

## 2. ストレージ設定

### storage.yaml
```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: optimum-benchmark-models-pv
  labels:
    type: local
    app: optimum-benchmark
spec:
  storageClassName: manual
  capacity:
    storage: 50Gi
  accessModes:
    - ReadWriteMany
  persistentVolumeReclaimPolicy: Retain
  hostPath:
    path: /mnt/optimum-models
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: optimum-benchmark-models-pvc
  namespace: ml-benchmark
  labels:
    app: optimum-benchmark
spec:
  storageClassName: manual
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 50Gi
---
apiVersion: v1
kind: PersistentVolume
metadata:
  name: optimum-benchmark-results-pv
  labels:
    type: local
    app: optimum-benchmark
spec:
  storageClassName: manual
  capacity:
    storage: 100Gi
  accessModes:
    - ReadWriteMany
  persistentVolumeReclaimPolicy: Retain
  hostPath:
    path: /mnt/benchmark-results
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: optimum-benchmark-results-pvc
  namespace: ml-benchmark
  labels:
    app: optimum-benchmark
spec:
  storageClassName: manual
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 100Gi
```

## 2. Namespace作成

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: ml-benchmark
  labels:
    name: ml-benchmark
    app: optimum-benchmark
```

## 3. ConfigMap設定

### ベンチマーク設定

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: benchmark-configs
  namespace: ml-benchmark
  labels:
    app: optimum-benchmark
data:
  pytorch_bert.yaml: |
    defaults:
      - benchmark_config

    benchmark_name: pytorch_bert
    
    backend:
      _target_: optimum_benchmark.backends.pytorch.config.PyTorchConfig
      model: bert-base-uncased
      device: cuda
      device_ids: "0"
      no_weights: false
      torch_dtype: float16
      
    launcher:
      _target_: optimum_benchmark.launchers.process.config.ProcessConfig
      
    scenario:
      _target_: optimum_benchmark.scenarios.inference.config.InferenceConfig
      latency: true
      memory: true
      energy: false
      input_shapes:
        batch_size: [1, 2, 4, 8]
        sequence_length: [16, 32, 64, 128, 256, 512]
      warmup_runs: 10
      
    hydra:
      job:
        chdir: true

  vllm_llama.yaml: |
    defaults:
      - benchmark_config

    benchmark_name: vllm_llama
    
    backend:
      _target_: optimum_benchmark.backends.vllm.config.vLLMConfig
      model: meta-llama/Llama-2-7b-chat-hf
      device: cuda
      device_ids: "0"
      dtype: float16
      max_model_len: 2048
      
    launcher:
      _target_: optimum_benchmark.launchers.process.config.ProcessConfig
      
    scenario:
      _target_: optimum_benchmark.scenarios.inference.config.InferenceConfig
      latency: true
      memory: true
      energy: true
      new_tokens: 50
      warmup_runs: 5

  onnx_resnet.yaml: |
    defaults:
      - benchmark_config

    benchmark_name: onnx_resnet
    
    backend:
      _target_: optimum_benchmark.backends.onnxruntime.config.ORTConfig
      model: microsoft/resnet-50
      device: cuda
      device_ids: "0"
      provider: CUDAExecutionProvider
      
    launcher:
      _target_: optimum_benchmark.launchers.process.config.ProcessConfig
      
    scenario:
      _target_: optimum_benchmark.scenarios.inference.config.InferenceConfig
      latency: true
      memory: true
      input_shapes:
        batch_size: [1, 4, 8, 16, 32]
      warmup_runs: 10

  benchmark_runner.py: |
    #!/usr/bin/env python3
    """
    Kubernetes向けOptimum-Benchmarkランナー
    """
    import os
    import json
    import logging
    from pathlib import Path
    from optimum_benchmark import Benchmark, BenchmarkConfig
    from optimum_benchmark.logging_utils import setup_logging

    def run_benchmark(config_path: str, output_dir: str):
        """ベンチマーク実行"""
        setup_logging(level="INFO", handlers=["console"])
        
        config = BenchmarkConfig.from_yaml(config_path)
        benchmark = Benchmark(config)
        
        # ベンチマーク実行
        report = benchmark.launch()
        
        # 結果保存
        output_path = Path(output_dir)
        output_path.mkdir(parents=True, exist_ok=True)
        
        # JSON形式で保存
        with open(output_path / "benchmark_report.json", "w") as f:
            json.dump(report.to_dict(), f, indent=2)
            
        # サマリー出力
        print(f"Benchmark completed: {config.benchmark_name}")
        print(f"Results saved to: {output_path}")
        
        return report

    if __name__ == "__main__":
        config_file = os.getenv("BENCHMARK_CONFIG", "pytorch_bert.yaml")
        output_directory = os.getenv("OUTPUT_DIR", "/results")
        
        run_benchmark(f"/configs/{config_file}", output_directory)

  requirements.txt: |
    optimum-benchmark
    torch
    transformers
    accelerate
    datasets
    pillow
    requests
```

## 4. ベンチマークJob設定

### PyTorch BERTベンチマーク

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: pytorch-bert-benchmark
  namespace: ml-benchmark
  labels:
    app: optimum-benchmark
    benchmark-type: pytorch
spec:
  template:
    metadata:
      labels:
        app: optimum-benchmark
        benchmark-type: pytorch
    spec:
      restartPolicy: Never
      nodeSelector:
        nvidia.com/gpu.present: "true"
      tolerations:
      - key: nvidia.com/gpu
        operator: Exists
        effect: NoSchedule
      containers:
      - name: benchmark
        image: ghcr.io/huggingface/optimum-benchmark:latest-cuda
        imagePullPolicy: IfNotPresent
        
        env:
        - name: BENCHMARK_CONFIG
          value: "pytorch_bert.yaml"
        - name: OUTPUT_DIR
          value: "/results/pytorch-bert"
        - name: CUDA_VISIBLE_DEVICES
          value: "0"
        - name: HF_HOME
          value: "/models/cache"
        
        resources:
          limits:
            nvidia.com/gpu: 1
            memory: "16Gi"
            cpu: "8"
          requests:
            nvidia.com/gpu: 1
            memory: "8Gi"
            cpu: "4"
            
        volumeMounts:
        - name: benchmark-configs
          mountPath: /configs
          readOnly: true
        - name: models-storage
          mountPath: /models
        - name: results-storage
          mountPath: /results
        - name: benchmark-runner
          mountPath: /app
          
        command: ["python"]
        args: ["/app/benchmark_runner.py"]
        
      volumes:
      - name: benchmark-configs
        configMap:
          name: benchmark-configs
      - name: models-storage
        persistentVolumeClaim:
          claimName: optimum-benchmark-models-pvc
      - name: results-storage
        persistentVolumeClaim:
          claimName: optimum-benchmark-results-pvc
      - name: benchmark-runner
        configMap:
          name: benchmark-configs
          items:
          - key: benchmark_runner.py
            path: benchmark_runner.py
            mode: 0755
```

### vLLM Llamaベンチマーク

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: vllm-llama-benchmark
  namespace: ml-benchmark
  labels:
    app: optimum-benchmark
    benchmark-type: vllm
spec:
  template:
    metadata:
      labels:
        app: optimum-benchmark
        benchmark-type: vllm
    spec:
      restartPolicy: Never
      nodeSelector:
        nvidia.com/gpu.present: "true"
      tolerations:
      - key: nvidia.com/gpu
        operator: Exists
        effect: NoSchedule
      containers:
      - name: benchmark
        image: ghcr.io/huggingface/optimum-benchmark:latest-cuda
        imagePullPolicy: IfNotPresent
        
        env:
        - name: BENCHMARK_CONFIG
          value: "vllm_llama.yaml"
        - name: OUTPUT_DIR
          value: "/results/vllm-llama"
        - name: CUDA_VISIBLE_DEVICES
          value: "0"
        - name: HF_HOME
          value: "/models/cache"
        
        resources:
          limits:
            nvidia.com/gpu: 1
            memory: "32Gi"
            cpu: "16"
          requests:
            nvidia.com/gpu: 1
            memory: "16Gi"
            cpu: "8"
            
        volumeMounts:
        - name: benchmark-configs
          mountPath: /configs
          readOnly: true
        - name: models-storage
          mountPath: /models
        - name: results-storage
          mountPath: /results
        - name: benchmark-runner
          mountPath: /app
          
        command: ["python"]
        args: ["/app/benchmark_runner.py"]
        
      volumes:
      - name: benchmark-configs
        configMap:
          name: benchmark-configs
      - name: models-storage
        persistentVolumeClaim:
          claimName: optimum-benchmark-models-pvc
      - name: results-storage
        persistentVolumeClaim:
          claimName: optimum-benchmark-results-pvc
      - name: benchmark-runner
        configMap:
          name: benchmark-configs
          items:
          - key: benchmark_runner.py
            path: benchmark_runner.py
            mode: 0755
  backoffLimit: 3
```

## 5. CronJobスケジュール設定

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: optimum-benchmark-scheduled
  namespace: ml-benchmark
  labels:
    app: optimum-benchmark
spec:
  schedule: "0 2 * * 0"  # 毎週日曜日2時に実行
  jobTemplate:
    spec:
      template:
        metadata:
          labels:
            app: optimum-benchmark
            type: scheduled
        spec:
          restartPolicy: OnFailure
          nodeSelector:
            nvidia.com/gpu.present: "true"
          tolerations:
          - key: nvidia.com/gpu
            operator: Exists
            effect: NoSchedule
          containers:
          - name: benchmark-suite
            image: ghcr.io/huggingface/optimum-benchmark:latest-cuda
            imagePullPolicy: IfNotPresent
            
            env:
            - name: OUTPUT_DIR
              value: "/results/scheduled"
            - name: HF_HOME
              value: "/models/cache"
            
            resources:
              limits:
                nvidia.com/gpu: 1
                memory: "16Gi"
                cpu: "8"
              requests:
                nvidia.com/gpu: 1
                memory: "8Gi"
                cpu: "4"
                
            volumeMounts:
            - name: benchmark-configs
              mountPath: /configs
              readOnly: true
            - name: models-storage
              mountPath: /models
            - name: results-storage
              mountPath: /results
              
            command: ["/bin/bash"]
            args:
            - -c
            - |
              echo "Starting scheduled benchmark suite..."
              
              configs=("pytorch_bert.yaml" "onnx_resnet.yaml")
              
              for config in "${configs[@]}"; do
                echo "Running benchmark with config: $config"
                python /app/benchmark_runner.py
                sleep 60
              done
              
              echo "Scheduled benchmark suite completed"
              
          volumes:
          - name: benchmark-configs
            configMap:
              name: benchmark-configs
          - name: models-storage
            persistentVolumeClaim:
              claimName: optimum-benchmark-models-pvc
          - name: results-storage
            persistentVolumeClaim:
              claimName: optimum-benchmark-results-pvc
```

## 6. 結果可視化ダッシュボード

### Configファイル

####  dashboard-config.yaml
- Nginxのコンフィグレーションファイルを作成します。以下の内容で dashboard-config.yaml を作成してください。この設定は、Nginxが /usr/share/nginx/html からHTMLコンテンツを、/results からベンチマーク結果のJSONファイルを配信できるようにします。

```yaml
# dashboard-config.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: dashboard-config
  namespace: ml-benchmark
data:
  nginx.conf: |
    events {}
    http {
      server {
        listen 80;
        server_name localhost;

        location / {
          root /usr/share/nginx/html;
          index index.html;
        }

        location /results/ {
          alias /results/;
          autoindex on;
        }
      }
    }
```

#### dashboard-html.yaml
- ダッシュボード用の静的HTMLファイルを作成します。これは、ベンチマーク結果をブラウザで表示するための基本的なインターフェースです。以下の内容で dashboard-html.yaml を作成してください。

```yaml
# dashboard-html.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: dashboard-html
  namespace: ml-benchmark
data:
  index.html: |
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <title>Optimum-Benchmark Dashboard</title>
      <style>
        body { font-family: Arial, sans-serif; line-height: 1.6; padding: 20px; }
        h1 { color: #333; }
        .container { max-width: 800px; margin: auto; }
        a { color: #007BFF; text-decoration: none; }
        a:hover { text-decoration: underline; }
      </style>
    </head>
    <body>
      <div class="container">
        <h1>Optimum-Benchmark Results Dashboard</h1>
        <p>Welcome to the benchmark results dashboard. You can browse the raw JSON results from the links below.</p>
        <p>
          <a href="/results/">Browse All Results</a>
        </p>
        <h2>Benchmark Jobs</h2>
        <p>The latest benchmark job results are available here:</p>
        <ul>
          <li><a href="/results/pytorch-bert/benchmark_report.json">PyTorch BERT Report</a></li>
          <li><a href="/results/vllm-llama/benchmark_report.json">vLLM Llama Report</a></li>
        </ul>
      </div>
    </body>
    </html>
```

### Webダッシュボード

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: benchmark-dashboard
  namespace: ml-benchmark
  labels:
    app: benchmark-dashboard
spec:
  replicas: 1
  selector:
    matchLabels:
      app: benchmark-dashboard
  template:
    metadata:
      labels:
        app: benchmark-dashboard
    spec:
      containers:
      - name: dashboard
        image: nginx:alpine
        ports:
        - containerPort: 80
        volumeMounts:
        - name: dashboard-config
          mountPath: /etc/nginx/nginx.conf
          subPath: nginx.conf
        - name: dashboard-html
          mountPath: /usr/share/nginx/html
        - name: results-storage
          mountPath: /results
          readOnly: true
      volumes:
      - name: dashboard-config
        configMap:
          name: dashboard-config
      - name: dashboard-html
        configMap:
          name: dashboard-html
      - name: results-storage
        persistentVolumeClaim:
          claimName: optimum-benchmark-results-pvc
---
apiVersion: v1
kind: Service
metadata:
  name: benchmark-dashboard-service
  namespace: ml-benchmark
  labels:
    app: benchmark-dashboard
spec:
  type: NodePort
  ports:
  - port: 80
    targetPort: 80
    nodePort: 31888
    name: http
  selector:
    app: benchmark-dashboard
```

## 7. デプロイ手順

### Step 1: 名前空間作成
```bash
kubectl apply -f namespace.yaml
```

### Step 2: ストレージ設定
```bash
# ホストディレクトリ作成
kubectl debug node/gpu-node -it --image=busybox -- sh -c "
  mkdir -p /host/mnt/optimum-models
  mkdir -p /host/mnt/benchmark-results
  chmod 755 /host/mnt/optimum-models
  chmod 755 /host/mnt/benchmark-results
"

kubectl apply -f storage.yaml
```

### Step 3: ConfigMap適用
```bash
kubectl apply -f configmap.yaml
```

### Step 4: ベンチマーク実行
```bash
# 単発実行
kubectl apply -f pytorch-bert-job.yaml

# 実行状況確認
kubectl get jobs -n ml-benchmark
kubectl get pods -n ml-benchmark

# ログ確認
POD_NAME=$(kubectl get pods -n ml-benchmark -l job-name=pytorch-bert-benchmark --no-headers | awk '{print $1}')
kubectl logs $POD_NAME -n ml-benchmark -f
```

### Step 5: スケジュール設定
```bash
kubectl apply -f cronjob.yaml
```

### Step 6: ダッシュボード起動
```bash
kubectl apply -f dashboard-config.yaml
kubectl apply -f dashboard-html.yaml
kubectl apply -f dashboard.yaml

# アクセス確認
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
echo "Dashboard: http://$NODE_IP:31888"
```

## 8. 運用・管理

### ベンチマーク実行状況確認
```bash
# Job一覧
kubectl get jobs -n ml-benchmark

# Pod状況
kubectl get pods -n ml-benchmark

# CronJob状況
kubectl get cronjobs -n ml-benchmark

# リソース使用量
kubectl top pods -n ml-benchmark
```

### 結果確認
```bash
# 結果ディレクトリ確認
kubectl exec -n ml-benchmark deployment/benchmark-dashboard -- ls -la /results

# 特定ベンチマーク結果表示
kubectl exec -n ml-benchmark deployment/benchmark-dashboard -- cat /results/pytorch-bert/benchmark_report.json
```

### トラブルシューティング
```bash
# Pod詳細確認
kubectl describe pod $POD_NAME -n ml-benchmark

# GPU割り当て確認
kubectl exec $POD_NAME -n ml-benchmark -- nvidia-smi

# モデルダウンロード状況
kubectl exec $POD_NAME -n ml-benchmark -- ls -la /models/cache
```

### クリーンアップ
```bash
# Job削除
kubectl delete jobs --all -n ml-benchmark

# CronJob削除
kubectl delete cronjobs --all -n ml-benchmark

#   dashboard 削除
kubectl delete -f dashboard-config.yaml
kubectl delete -f dashboard-html.yaml

# 名前空間削除
kubectl delete namespace ml-benchmark
```

## 9. カスタマイズ

### 新しいベンチマーク設定追加
1. ConfigMapに新しい設定を追加
2. 対応するJobマニフェストを作成
3. 必要に応じてDockerイメージをカスタマイズ

### スケーリング設定
- 複数GPU使用時のdevice_ids設定
- 分散実行用のTorchrunConfig使用
- ノードアフィニティ設定で特定GPUノード選択

### セキュリティ強化
- ServiceAccount設定
- RBAC設定
- NetworkPolicy適用
- Secret管理でAPIキー保護

## 10. パフォーマンス最適化

### リソース調整
- GPU数とメモリ使用量の最適化
- バッチサイズ調整
- 並列実行数の最適化

### ストレージ最適化
- SSD使用でI/O性能向上
- ネットワークストレージ活用
- モデルキャッシュ戦略

この手順書により、Kubernetes環境でOptimum-Benchmarkを効率的に運用できます。