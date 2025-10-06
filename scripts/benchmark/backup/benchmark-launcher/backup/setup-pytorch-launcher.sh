#!/bin/bash
# setup-pytorch-launcher.sh
# 小規模向け PyTorch Job Launcher 自動セットアップスクリプト

set -e

# 色付きログ用の関数
log_info() { echo -e "\033[1;34m[INFO]\033[0m $1"; }
log_success() { echo -e "\033[1;32m[SUCCESS]\033[0m $1"; }
log_warn() { echo -e "\033[1;33m[WARN]\033[0m $1"; }
log_error() { echo -e "\033[1;31m[ERROR]\033[0m $1"; }

# 設定
NAMESPACE=${NAMESPACE:-ml-training}
REGISTRY=${REGISTRY:-localhost:5000}
INGRESS_HOST=${INGRESS_HOST:-pytorch-jobs.local}
SKIP_IMAGES=${SKIP_IMAGES:-false}

log_info "🚀 PyTorch Job Launcher セットアップ開始"
echo "設定情報:"
echo "  - Namespace: $NAMESPACE"
echo "  - Registry: $REGISTRY"
echo "  - Ingress Host: $INGRESS_HOST"
echo "  - Skip Images: $SKIP_IMAGES"
echo ""

# 前提条件チェック
check_prerequisites() {
    log_info "📋 前提条件チェック..."
    
    # kubectl の確認
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl が見つかりません。インストールしてください。"
        exit 1
    fi
    
    # kubernetes接続確認
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Kubernetesクラスターに接続できません。"
        exit 1
    fi
    
    # Docker の確認（イメージビルド用）
    if [ "$SKIP_IMAGES" = "false" ] && ! command -v docker &> /dev/null; then
        log_error "Docker が見つかりません。SKIP_IMAGES=true を設定するか、Dockerをインストールしてください。"
        exit 1
    fi
    
    log_success "前提条件チェック完了"
}

# ディレクトリ構造作成
create_directories() {
    log_info "�� ディレクトリ構造作成..."
    
    mkdir -p {k8s,backend,frontend,docker}
    
    log_success "ディレクトリ作成完了"
}

# Training Operator インストール
install_training_operator() {
    log_info "🔧 Kubeflow Training Operator インストール..."
    
    # 既にインストールされているかチェック
    if kubectl get crd pytorchjobs.kubeflow.org &> /dev/null; then
        log_warn "Training Operator は既にインストールされています"
        return
    fi
    
    kubectl apply -k "github.com/kubeflow/training-operator/manifests/overlays/standalone?ref=v1.5.0"
    
    log_info "Training Operator の起動を待機中..."
    kubectl wait --for=condition=ready pod -l app=training-operator -n kubeflow --timeout=300s
    
    log_success "Training Operator インストール完了"
}

# Namespace と RBAC 設定
setup_namespace_rbac() {
    log_info "🏗️ Namespace と RBAC 設定..."
    
    # Namespace作成
    kubectl create namespace $NAMESPACE --dry-run=client -o yaml | kubectl apply -f -
    
    # RBAC設定
    cat > k8s/rbac.yaml << EOF
apiVersion: v1
kind: ServiceAccount
metadata:
  name: pytorch-job-launcher
  namespace: $NAMESPACE

---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  namespace: $NAMESPACE
  name: pytorch-job-manager
rules:
- apiGroups: ["kubeflow.org"]
  resources: ["pytorchjobs"]
  verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
- apiGroups: [""]
  resources: ["pods", "pods/log"]
  verbs: ["get", "list", "watch"]
- apiGroups: [""]
  resources: ["configmaps", "persistentvolumeclaims"]
  verbs: ["get", "list"]

---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: pytorch-job-launcher-binding
  namespace: $NAMESPACE
subjects:
- kind: ServiceAccount
  name: pytorch-job-launcher
  namespace: $NAMESPACE
roleRef:
  kind: Role
  name: pytorch-job-manager
  apiGroup: rbac.authorization.k8s.io
EOF

    kubectl apply -f k8s/rbac.yaml
    
    log_success "Namespace と RBAC 設定完了"
}

# 共有ストレージ設定
setup_storage() {
    log_info "💾 共有ストレージ設定..."
    
    cat > k8s/storage.yaml << EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: shared-pvc
  namespace: $NAMESPACE
spec:
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 50Gi
  # 環境に応じて storageClassName を設定
  # storageClassName: standard
EOF

    kubectl apply -f k8s/storage.yaml
    
    log_success "共有ストレージ設定完了"
}

# ConfigMaps 作成
create_configmaps() {
    log_info "⚙️ ConfigMaps 作成..."
    
    cat > k8s/configmaps.yaml << EOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: benchmark-config
  namespace: $NAMESPACE
data:
  distributed_config.yaml: |
    defaults:
      - benchmark: pytorch
      - launcher: torchrun
      - system: multi_gpu
    
    launcher:
      nproc_per_node: \${oc.env:GPUS_PER_NODE,4}
      nnodes: \${oc.env:NNODES,2}
    
    benchmark:
      model: \${oc.env:MODEL_NAME,"microsoft/DialoGPT-medium"}
      device: cuda
      device_ids: auto
      batch_size: \${oc.env:BATCH_SIZE,32}
      sequence_length: \${oc.env:SEQUENCE_LENGTH,512}
      max_steps: \${oc.env:MAX_STEPS,1000}
      warmup_steps: 10
      logging_steps: 10
      save_steps: 100
      output_dir: /shared/results
    
    system:
      gpus: \${oc.env:GPUS_PER_NODE,4}
      memory: 32
      distributed_backend: nccl

---
apiVersion: v1
kind: ConfigMap
metadata:
  name: frontend-nginx-config
  namespace: $NAMESPACE
data:
  default.conf: |
    server {
        listen 80;
        server_name localhost;
        root /usr/share/nginx/html;
        index index.html;

        location /api/ {
            proxy_pass http://pytorch-job-api-service:80/api/;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
            proxy_connect_timeout 30s;
            proxy_send_timeout 30s;
            proxy_read_timeout 30s;
        }

        location / {
            try_files \$uri \$uri/ /index.html;
            add_header Cache-Control "no-cache, no-store, must-revalidate";
        }

        location /health {
            access_log off;
            return 200 "healthy\\n";
            add_header Content-Type text/plain;
        }
    }
EOF

    kubectl apply -f k8s/configmaps.yaml
    
    log_success "ConfigMaps 作成完了"
}

# Backend API ファイル作成
create_backend_files() {
    log_info "🖥️ Backend API ファイル作成..."
    
    # requirements.txt
    cat > backend/requirements.txt << 'EOF'
fastapi==0.104.1
uvicorn==0.24.0
kubernetes==28.1.0
pydantic==2.5.0
PyYAML==6.0.1
EOF

    # main.py
    cat > backend/main.py << 'EOF'
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from kubernetes import client, config
from kubernetes.client.rest import ApiException
import logging
from datetime import datetime
from typing import List, Optional
import os

app = FastAPI(title="PyTorchJob Launcher API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ログ設定
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Kubernetes client setup
try:
    config.load_incluster_config()
    logger.info("Loaded in-cluster config")
except:
    try:
        config.load_kube_config()
        logger.info("Loaded kube config")
    except:
        logger.error("Could not load kubernetes config")
        raise

custom_api = client.CustomObjectsApi()
v1 = client.CoreV1Api()

class JobConfig(BaseModel):
    name: str
    model: str
    nodes: int = 2
    gpus_per_node: int = 4
    batch_size: int = 32
    sequence_length: int = 512
    max_steps: int = 1000
    namespace: str = "ml-training"

class JobResponse(BaseModel):
    id: str
    name: str
    status: str
    start_time: Optional[str] = None
    model: str
    nodes: int
    gpus_per_node: int

@app.get("/health")
async def health():
    return {"status": "healthy", "timestamp": datetime.now().isoformat()}

@app.get("/")
async def root():
    return {"message": "PyTorchJob Launcher API", "version": "1.0.0"}

@app.post("/api/jobs", response_model=JobResponse)
async def launch_job(job_config: JobConfig):
    logger.info(f"Launching job: {job_config.name}")
    
    try:
        # PyTorchJob マニフェスト生成
        pytorch_job = {
            "apiVersion": "kubeflow.org/v1",
            "kind": "PyTorchJob",
            "metadata": {
                "name": job_config.name,
                "namespace": job_config.namespace,
                "labels": {
                    "app": "pytorch-job-launcher",
                    "job-type": "optimum-benchmark"
                }
            },
            "spec": {
                "pytorchReplicaSpecs": {
                    "Master": {
                        "replicas": 1,
                        "restartPolicy": "OnFailure",
                        "template": {
                            "spec": {
                                "containers": [{
                                    "name": "pytorch",
                                    "image": "pytorch/pytorch:2.1.0-cuda12.1-cudnn8-devel",
                                    "command": [
                                        "python", "-c", '''
import torch
import sys
import time
import os

print(f"PyTorch version: {torch.__version__}")
print(f"CUDA available: {torch.cuda.is_available()}")
print(f"CUDA device count: {torch.cuda.device_count()}")

model_name = os.environ.get("MODEL_NAME", "test-model")
batch_size = int(os.environ.get("BATCH_SIZE", "32"))
max_steps = int(os.environ.get("MAX_STEPS", "100"))

print(f"Model: {model_name}")
print(f"Batch size: {batch_size}")
print(f"Max steps: {max_steps}")

# シンプルなベンチマーク実行
for step in range(max_steps):
    if torch.cuda.is_available():
        # GPU上でのダミー計算
        x = torch.randn(batch_size, 512, device="cuda")
        y = torch.nn.functional.relu(x)
        loss = torch.mean(y)
    else:
        # CPU上でのダミー計算
        x = torch.randn(batch_size, 512)
        y = torch.nn.functional.relu(x)
        loss = torch.mean(y)
    
    if step % 10 == 0:
        print(f"Step {step}/{max_steps} - Loss: {loss:.4f}")
    
    time.sleep(0.1)

print("Benchmark completed successfully!")
                                        '''
                                    ],
                                    "env": [
                                        {"name": "MODEL_NAME", "value": job_config.model},
                                        {"name": "BATCH_SIZE", "value": str(job_config.batch_size)},
                                        {"name": "MAX_STEPS", "value": str(job_config.max_steps)},
                                        {"name": "SEQUENCE_LENGTH", "value": str(job_config.sequence_length)}
                                    ],
                                    "resources": {
                                        "requests": {
                                            "memory": "2Gi",
                                            "cpu": "1"
                                        },
                                        "limits": {
                                            "memory": "4Gi", 
                                            "cpu": "2"
                                        }
                                    }
                                }]
                            }
                        }
                    }
                }
            }
        }
        
        # GPU リソース要求を追加（GPUが利用可能な場合）
        if job_config.gpus_per_node > 0:
            pytorch_job["spec"]["pytorchReplicaSpecs"]["Master"]["template"]["spec"]["containers"][0]["resources"]["requests"]["nvidia.com/gpu"] = job_config.gpus_per_node
            pytorch_job["spec"]["pytorchReplicaSpecs"]["Master"]["template"]["spec"]["containers"][0]["resources"]["limits"]["nvidia.com/gpu"] = job_config.gpus_per_node
        
        # マルチノード設定
        if job_config.nodes > 1:
            pytorch_job["spec"]["pytorchReplicaSpecs"]["Worker"] = {
                "replicas": job_config.nodes - 1,
                "restartPolicy": "OnFailure",
                "template": pytorch_job["spec"]["pytorchReplicaSpecs"]["Master"]["template"]
            }
        
        # PyTorchJob 作成
        result = custom_api.create_namespaced_custom_object(
            group="kubeflow.org",
            version="v1",
            namespace=job_config.namespace,
            plural="pytorchjobs",
            body=pytorch_job
        )
        
        logger.info(f"Job {job_config.name} created successfully")
        
        return JobResponse(
            id=result["metadata"]["name"],
            name=job_config.name,
            status="Running",
            start_time=datetime.now().isoformat(),
            model=job_config.model,
            nodes=job_config.nodes,
            gpus_per_node=job_config.gpus_per_node
        )
        
    except ApiException as e:
        logger.error(f"Kubernetes API error: {e}")
        raise HTTPException(status_code=400, detail=f"Failed to create job: {e.reason}")
    except Exception as e:
        logger.error(f"Unexpected error: {e}")
        raise HTTPException(status_code=500, detail=f"Internal server error: {str(e)}")

@app.get("/api/jobs", response_model=List[JobResponse])
async def list_jobs(namespace: str = "ml-training"):
    try:
        jobs = custom_api.list_namespaced_custom_object(
            group="kubeflow.org",
            version="v1",
            namespace=namespace,
            plural="pytorchjobs"
        )
        
        job_list = []
        for job in jobs["items"]:
            status_info = job.get("status", {})
            conditions = status_info.get("conditions", [])
            
            job_status = "Pending"
            if conditions:
                for condition in conditions:
                    if condition.get("type") == "Succeeded" and condition.get("status") == "True":
                        job_status = "Completed"
                        break
                    elif condition.get("type") == "Failed" and condition.get("status") == "True":
                        job_status = "Failed"
                        break
                    elif condition.get("type") == "Running" and condition.get("status") == "True":
                        job_status = "Running"
            
            # メタデータから情報を取得
            labels = job["metadata"].get("labels", {})
            
            job_list.append(JobResponse(
                id=job["metadata"]["name"],
                name=job["metadata"]["name"],
                status=job_status,
                start_time=job["metadata"].get("creationTimestamp"),
                model=labels.get("model", "unknown"),
                nodes=1,  # 簡略化
                gpus_per_node=0  # 簡略化
            ))
        
        return job_list
        
    except ApiException as e:
        logger.error(f"Failed to list jobs: {e}")
        raise HTTPException(status_code=500, detail=f"Failed to list jobs: {e.reason}")

@app.delete("/api/jobs/{job_name}")
async def stop_job(job_name: str, namespace: str = "ml-training"):
    try:
        custom_api.delete_namespaced_custom_object(
            group="kubeflow.org",
            version="v1",
            namespace=namespace,
            plural="pytorchjobs",
            name=job_name
        )
        logger.info(f"Job {job_name} deleted successfully")
        return {"message": f"Job {job_name} deleted successfully"}
    except ApiException as e:
        logger.error(f"Failed to delete job {job_name}: {e}")
        raise HTTPException(status_code=404, detail=f"Job not found: {e.reason}")

@app.get("/api/jobs/{job_name}/logs")
async def get_job_logs(job_name: str, namespace: str = "ml-training"):
    try:
        pod_name = f"{job_name}-master-0"
        logs = v1.read_namespaced_pod_log(
            name=pod_name,
            namespace=namespace,
            container="pytorch",
            tail_lines=1000
        )
        return {"logs": logs}
    except ApiException as e:
        logger.warning(f"Failed to get logs for {job_name}: {e}")
        return {"logs": f"Logs not available: {e.reason}"}

if __name__ == "__main__":
    import uvicorn
    port = int(os.environ.get("PORT", 8000))
    uvicorn.run(app, host="0.0.0.0", port=port)
EOF

    # Dockerfile
    cat > backend/Dockerfile << 'EOF'
FROM python:3.9-slim

WORKDIR /app

# システム依存関係
RUN apt-get update && apt-get install -y \
    curl \
    && rm -rf /var/lib/apt/lists/* \
    && apt-get clean

# Python依存関係
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

# アプリケーションコード
COPY main.py .

# 非rootユーザー作成
RUN useradd -m -u 1000 appuser && \
    chown -R appuser:appuser /app
USER appuser

EXPOSE 8000

# ヘルスチェック
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF

    log_success "Backend API ファイル作成完了"
}

# Frontend ファイル作成
create_frontend_files() {
    log_info "🌐 Frontend ファイル作成..."
    
    mkdir -p frontend/public
    
    # index.html
    cat > frontend/public/index.html << 'EOF'
<!DOCTYPE html>
<html lang="ja">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>PyTorch Job Launcher</title>
    <script src="https://unpkg.com/react@18/umd/react.development.js"></script>
    <script src="https://unpkg.com/react-dom@18/umd/react-dom.development.js"></script>
    <script src="https://unpkg.com/@babel/standalone/babel.min.js"></script>
    <script src="https://cdn.tailwindcss.com"></script>
    <link rel="icon" href="data:image/svg+xml,<svg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 100 100%22><text y=%22.9em%22 font-size=%2290%22>🚀</text></svg>">
</head>
<body class="bg-gray-50">
    <div id="root"></div>

    <script type="text/babel">
        const { useState, useEffect } = React;

        function App() {
            const [jobs, setJobs] = useState([]);
            const [isLoading, setIsLoading] = useState(false);
            const [error, setError] = useState(null);
            const [selectedJob, setSelectedJob] = useState(null);
            const [logs, setLogs] = useState('');
            const [jobConfig, setJobConfig] = useState({
                name: 'pytorch-job-' + Date.now(),
                model: 'microsoft/DialoGPT-medium',
                nodes: 1,
                gpus_per_node: 0,
                batch_size: 32,
                sequence_length: 512,
                max_steps: 100,
                namespace: 'ml-training'
            });

            useEffect(() => {
                fetchJobs();
                const interval = setInterval(fetchJobs, 10000);
                return () => clearInterval(interval);
            }, []);

            const fetchJobs = async () => {
                try {
                    const response = await fetch('/api/jobs');
                    if (response.ok) {
                        const data = await response.json();
                        setJobs(data);
                        setError(null);
                    }
                } catch (error) {
                    console.error('Error fetching jobs:', error);
                    setError('ジョブ一覧の取得に失敗しました');
                }
            };

            const handleLaunchJob = async () => {
                setIsLoading(true);
                setError(null);
                try {
                    const response = await fetch('/api/jobs', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify(jobConfig)
                    });
                    
                    if (response.ok) {
                        fetchJobs();
                        setJobConfig(prev => ({
                            ...prev,
                            name: 'pytorch-job-' + Date.now()
                        }));
                    } else {
                        const errorData = await response.json();
                        setError(errorData.detail || 'ジョブの起動に失敗しました');
                    }
                } catch (error) {
                    console.error('Error launching job:', error);
                    setError('ジョブの起動に失敗しました: ' + error.message);
                } finally {
                    setIsLoading(false);
                }
            };

            const handleDeleteJob = async (jobName) => {
                if (!confirm(`ジョブ "${jobName}" を削除しますか？`)) return;
                
                try {
                    const response = await fetch(`/api/jobs/${jobName}`, { method: 'DELETE' });
                    if (response.ok) {
                        fetchJobs();
                    } else {
                        setError('ジョブの削除に失敗しました');
                    }
                } catch (error) {
                    console.error('Error deleting job:', error);
                    setError('ジョブの削除に失敗しました');
                }
            };

            const handleViewLogs = async (job) => {
                setSelectedJob(job);
                setLogs('ログを読み込み中...');
                
                try {
                    const response = await fetch(`/api/jobs/${job.name}/logs`);
                    if (response.ok) {
                        const data = await response.json();
                        setLogs(data.logs || 'ログが見つかりません');
                    } else {
                        setLogs('ログの取得に失敗しました');
                    }
                } catch (error) {
                    setLogs('ログの取得エラー: ' + error.message);
                }
            };

            const getStatusColor = (status) => {
                switch (status?.toLowerCase()) {
                    case 'running': return 'bg-blue-100 text-blue-800';
                    case 'completed': return 'bg-green-100 text-green-800';
                    case 'failed': return 'bg-red-100 text-red-800';
                    default: return 'bg-gray-100 text-gray-800';
                }
            };

            return (
                <div className="container mx-auto p-6 max-w-7xl">
                    {/* ヘッダー */}
                    <div className="mb-8">
                        <h1 className="text-3xl font-bold text-gray-900 mb-2 flex items-center">
                            🚀 PyTorch Job Launcher
                        </h1>
                        <p className="text-gray-600">
                            分散PyTorchジョブを簡単に起動・管理
                        </p>
                    </div>

                    {/* エラー表示 */}
                    {error && (
                        <div className="mb-6 bg-red-50 border border-red-200 rounded-md p-4">
                            <div className="flex items-center">
                                <span className="text-red-700">⚠️ {error}</span>
                                <button
                                    onClick={() => setError(null)}
                                    className="ml-auto text-red-400 hover:text-red-600"
                                >
                                    ✕
                                </button>
                            </div>
                        </div>
                    )}
                    
                    <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
                        {/* ジョブ設定パネル */}
                        <div className="bg-white rounded-lg shadow p-6">
                            <h2 className="text-xl font-semibold mb-4 flex items-center">
                                ⚙️ 新しいジョブを起動
                            </h2>
                            <div className="space-y-4">
                                <input
                                    type="text"
                                    placeholder="ジョブ名"
                                    className="w-full p-3 border rounded-md focus:ring-2 focus:ring-blue-500 focus:border-blue-500"
                                    value={jobConfig.name}
                                    onChange={(e) => setJobConfig(prev => ({...prev, name: e.target.value}))}
                                />
                                
                                <select
                                    className="w-full p-3 border rounded-md focus:ring-2 focus:ring-blue-500 focus:border-blue-500"
                                    value={jobConfig.model}
                                    onChange={(e) => setJobConfig(prev => ({...prev, model: e.target.value}))}
                                >
                                    <option value="microsoft/DialoGPT-small">DialoGPT-small</option>
                                    <option value="microsoft/DialoGPT-medium">DialoGPT-medium</option>
                                    <option value="microsoft/DialoGPT-large">DialoGPT-large</option>
                                    <option value="gpt2">GPT-2</option>
                                    <option value="bert-base-uncased">BERT Base</option>
                                </select>
                                
                                <div className="grid grid-cols-2 gap-3">
                                    <div>
                                        <label className="block text-sm font-medium text-gray-700 mb-1">
                                            ノード数
                                        </label>
                                        <input
                                            type="number"
                                            min="1"
                                            max="8"
                                            className="w-full p-3 border rounded-md focus:ring-2 focus:ring-blue-500 focus:border-blue-500"
                                            value={jobConfig.nodes}
                                            onChange={(e) => setJobConfig(prev => ({...prev, nodes: parseInt(e.target.value) || 1}))}
                                        />
                                    </div>
                                    <div>
                                        <label className="block text-sm font-medium text-gray-700 mb-1">
                                            ノードあたりGPU数
                                        </label>
                                        <input
                                            type="number"
                                            min="0"
                                            max="8"
                                            className="w-full p-3 border rounded-md focus:ring-2 focus:ring-blue-500 focus:border-blue-500"
                                            value={jobConfig.gpus_per_node}
                                            onChange={(e) => setJobConfig(prev => ({...prev, gpus_per_node: parseInt(e.target.value) || 0}))}
                                        />
                                    </div>
                                </div>
                                
                                <div className="grid grid-cols-2 gap-3">
                                    <div>
                                        <label className="block text-sm font-medium text-gray-700 mb-1">
                                            バッチサイズ
                                        </label>
                                        <input
                                            type="number"
                                            className="w-full p-3 border rounded-md focus:ring-2 focus:ring-blue-500 focus:border-blue-500"
                                            value={jobConfig.batch_size}
                                            onChange={(e) => setJobConfig(prev => ({...prev, batch_size: parseInt(e.target.value) || 1}))}
                                        />
                                    </div>
                                    <div>
                                        <label className="block text-sm font-medium text-gray-700 mb-1">
                                            最大ステップ数
                                        </label>
                                        <input
                                            type="number"
                                            className="w-full p-3 border rounded-md focus:ring-2 focus:ring-blue-500 focus:border-blue-500"
                                            value={jobConfig.max_steps}
                                            onChange={(e) => setJobConfig(prev => ({...prev, max_steps: parseInt(e.target.value) || 1}))}
                                        />
                                    </div>
                                </div>
                                
                                <button
                                    onClick={handleLaunchJob}
                                    disabled={isLoading}
                                    className="w-full bg-blue-600 text-white p-3 rounded-md hover:bg-blue-700 disabled:bg-blue-400 font-medium transition-colors"
                                >
                                    {isLoading ? '🚀 起動中...' : '🚀 ジョブ起動'}
                                </button>
                            </div>
                        </div>

                        {/* ジョブ一覧パネル */}
                        <div className="bg-white rounded-lg shadow">
                            <div className="p-6 border-b">
                                <h2 className="text-xl font-semibold flex items-center justify-between">
                                    📊 ジョブ一覧
                                    <span className="text-sm font-normal text-gray-500">
                                        {jobs.length} 件
                                    </span>
                                </h2>
                            </div>
                            <div className="divide-y max-h-96 overflow-y-auto">
                                {jobs.map(job => (
                                    <div key={job.id} className="p-4 hover:bg-gray-50 transition-colors">
                                        <div className="flex justify-between items-start">
                                            <div className="flex-1">
                                                <h3 className="font-medium text-gray-900">{job.name}</h3>
                                                <div className="mt-1 space-y-1">
                                                    <span className={`inline-flex px-2 py-1 text-xs font-medium rounded-full ${getStatusColor(job.status)}`}>
                                                        {job.status}
                                                    </span>
                                                    <div className="text-sm text-gray-600">
                                                        モデル: {job.model}
                                                    </div>
                                                    {job.start_time && (
                                                        <div className="text-sm text-gray-600">
                                                            開始: {new Date(job.start_time).toLocaleString()}
                                                        </div>
                                                    )}
                                                </div>
                                            </div>
                                            <div className="flex space-x-2 ml-4">
                                                <button
                                                    onClick={() => handleViewLogs(job)}
                                                    className="p-2 text-blue-600 hover:bg-blue-50 rounded transition-colors"
                                                    title="ログ表示"
                                                >
                                                    📋
                                                </button>
                                                <button
                                                    onClick={() => handleDeleteJob(job.name)}
                                                    className="p-2 text-red-600 hover:bg-red-50 rounded transition-colors"
                                                    title="削除"
                                                >
                                                    🗑️
                                                </button>
                                            </div>
                                        </div>
                                    </div>
                                ))}
                                {jobs.length === 0 && (
                                    <div className="p-8 text-center text-gray-500">
                                        📭 ジョブがありません
                                        <br />
                                        左のパネルから新しいジョブを起動してください
                                    </div>
                                )}
                            </div>
                        </div>
                    </div>

                    {/* ログモーダル */}
                    {selectedJob && (
                        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center p-4 z-50">
                            <div className="bg-white rounded-lg shadow-xl max-w-4xl w-full max-h-3/4 overflow-hidden">
                                <div className="p-4 border-b flex justify-between items-center">
                                    <h3 className="text-lg font-semibold">
                                        �� {selectedJob.name} のログ
                                    </h3>
                                    <button
                                        onClick={() => setSelectedJob(null)}
                                        className="text-gray-400 hover:text-gray-600 text-2xl"
                                    >
                                        ✕
                                    </button>
                                </div>
                                <div className="p-4 overflow-auto max-h-96">
                                    <pre className="text-sm bg-gray-900 text-green-400 p-4 rounded whitespace-pre-wrap font-mono">
                                        {logs}
                                    </pre>
                                </div>
                                <div className="p-4 border-t flex justify-end">
                                    <button
                                        onClick={() => handleViewLogs(selectedJob)}
                                        className="mr-2 px-4 py-2 bg-gray-100 text-gray-700 rounded hover:bg-gray-200"
                                    >
                                        🔄 更新
                                    </button>
                                    <button
                                        onClick={() => setSelectedJob(null)}
                                        className="px-4 py-2 bg-blue-600 text-white rounded hover:bg-blue-700"
                                    >
                                        閉じる
                                    </button>
                                </div>
                            </div>
                        </div>
                    )}

                    {/* フッター */}
                    <div className="mt-8 text-center text-sm text-gray-500">
                        <p>PyTorch Job Launcher v1.0.0 | Kubernetes + Training Operator</p>
                    </div>
                </div>
            );
        }

        ReactDOM.render(<App />, document.getElementById('root'));
    </script>
</body>
</html>
EOF

    # Dockerfile
    cat > frontend/Dockerfile << 'EOF'
FROM nginx:alpine

# HTML ファイルコピー
COPY public/index.html /usr/share/nginx/html/

# 非rootユーザー設定
RUN addgroup -g 1000 -S appgroup && \
    adduser -u 1000 -S appuser -G appgroup && \
    chown -R appuser:appgroup /usr/share/nginx/html /var/cache/nginx /var/run /var/log/nginx

# デフォルト設定削除（ConfigMapから提供）
RUN rm /etc/nginx/conf.d/default.conf

# nginxプロセス用のディレクトリ権限設定
RUN touch /var/run/nginx.pid && \
    chown appuser:appgroup /var/run/nginx.pid

USER appuser

EXPOSE 8080

CMD ["nginx", "-g", "daemon off;"]
EOF

    log_success "Frontend ファイル作成完了"
}

# Docker イメージビルド
build_docker_images() {
    if [ "$SKIP_IMAGES" = "true" ]; then
        log_warn "Docker イメージビルドをスキップしています"
        return
    fi

    log_info "🏗️ Docker イメージビルド..."
    
    # Backend イメージビルド
    log_info "Backend イメージビルド中..."
    docker build -t ${REGISTRY}/pytorch-job-api:latest backend/
    if [ $? -eq 0 ]; then
        log_success "Backend イメージビルド完了"
        if [[ "$REGISTRY" != "localhost:"* ]]; then
            docker push ${REGISTRY}/pytorch-job-api:latest
        fi
    else
        log_error "Backend イメージビルド失敗"
        exit 1
    fi
    
    # Frontend イメージビルド
    log_info "Frontend イメージビルド中..."
    docker build -t ${REGISTRY}/pytorch-job-frontend:latest frontend/
    if [ $? -eq 0 ]; then
        log_success "Frontend イメージビルド完了"
        if [[ "$REGISTRY" != "localhost:"* ]]; then
            docker push ${REGISTRY}/pytorch-job-frontend:latest
        fi
    else
        log_error "Frontend イメージビルド失敗"
        exit 1
    fi
}

# Kubernetes デプロイメント
deploy_to_kubernetes() {
    log_info "☸️ Kubernetes デプロイメント..."
    
    cat > k8s/deployments.yaml << EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: pytorch-job-api
  namespace: $NAMESPACE
  labels:
    app: pytorch-job-api
spec:
  replicas: 1
  selector:
    matchLabels:
      app: pytorch-job-api
  template:
    metadata:
      labels:
        app: pytorch-job-api
    spec:
      serviceAccountName: pytorch-job-launcher
      containers:
      - name: api
        image: ${REGISTRY}/pytorch-job-api:latest
        ports:
        - containerPort: 8000
        env:
        - name: DEFAULT_NAMESPACE
          value: "$NAMESPACE"
        resources:
          requests:
            memory: "256Mi"
            cpu: "100m"
          limits:
            memory: "512Mi"
            cpu: "200m"
        livenessProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 30
          periodSeconds: 30
          timeoutSeconds: 10
          failureThreshold: 3
        readinessProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 10
          periodSeconds: 10
          timeoutSeconds: 5
          failureThreshold: 3
        securityContext:
          runAsNonRoot: true
          runAsUser: 1000
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: false
          capabilities:
            drop:
            - ALL

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: pytorch-job-frontend
  namespace: $NAMESPACE
  labels:
    app: pytorch-job-frontend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: pytorch-job-frontend
  template:
    metadata:
      labels:
        app: pytorch-job-frontend
    spec:
      containers:
      - name: frontend
        image: ${REGISTRY}/pytorch-job-frontend:latest
        ports:
        - containerPort: 8080
        volumeMounts:
        - name: frontend-config
          mountPath: /etc/nginx/conf.d
        - name: tmp
          mountPath: /tmp
        - name: var-cache-nginx
          mountPath: /var/cache/nginx
        - name: var-run
          mountPath: /var/run
        resources:
          requests:
            memory: "64Mi"
            cpu: "50m"
          limits:
            memory: "128Mi"
            cpu: "100m"
        livenessProbe:
          httpGet:
            path: /health
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 30
        readinessProbe:
          httpGet:
            path: /health
            port: 8080
          initialDelaySeconds: 10
          periodSeconds: 10
        securityContext:
          runAsNonRoot: true
          runAsUser: 1000
          allowPrivilegeEscalation: false
          capabilities:
            drop:
            - ALL
      volumes:
      - name: frontend-config
        configMap:
          name: frontend-nginx-config
      - name: tmp
        emptyDir: {}
      - name: var-cache-nginx
        emptyDir: {}
      - name: var-run
        emptyDir: {}

---
apiVersion: v1
kind: Service
metadata:
  name: pytorch-job-api-service
  namespace: $NAMESPACE
  labels:
    app: pytorch-job-api
spec:
  selector:
    app: pytorch-job-api
  ports:
  - name: http
    port: 80
    targetPort: 8000
    protocol: TCP
  type: ClusterIP

---
apiVersion: v1
kind: Service
metadata:
  name: pytorch-job-frontend-service
  namespace: $NAMESPACE
  labels:
    app: pytorch-job-frontend
spec:
  selector:
    app: pytorch-job-frontend
  ports:
  - name: http
    port: 80
    targetPort: 8080
    protocol: TCP
  type: ClusterIP

---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: pytorch-job-ui-ingress
  namespace: $NAMESPACE
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
    nginx.ingress.kubernetes.io/ssl-redirect: "false"
    nginx.ingress.kubernetes.io/proxy-body-size: "50m"
    nginx.ingress.kubernetes.io/proxy-connect-timeout: "30"
    nginx.ingress.kubernetes.io/proxy-send-timeout: "30"
    nginx.ingress.kubernetes.io/proxy-read-timeout: "30"
spec:
  ingressClassName: nginx
  rules:
  - host: $INGRESS_HOST
    http:
      paths:
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: pytorch-job-api-service
            port:
              number: 80
      - path: /
        pathType: Prefix
        backend:
          service:
            name: pytorch-job-frontend-service
            port:
              number: 80
EOF

    kubectl apply -f k8s/deployments.yaml
    
    log_info "デプロイメント確認中..."
    kubectl rollout status deployment/pytorch-job-api -n $NAMESPACE --timeout=300s
    kubectl rollout status deployment/pytorch-job-frontend -n $NAMESPACE --timeout=300s
    
    log_success "Kubernetes デプロイメント完了"
}

# 動作確認
verify_deployment() {
    log_info "🔍 動作確認..."
    
    # Pod 状態確認
    log_info "Pod 状態確認:"
    kubectl get pods -n $NAMESPACE
    
    # サービス確認
    log_info "Service 状態確認:"
    kubectl get services -n $NAMESPACE
    
    # Ingress確認
    log_info "Ingress 状態確認:"
    kubectl get ingress -n $NAMESPACE
    
    # API ヘルスチェック
    log_info "API ヘルスチェック実行中..."
    sleep 10
    
    API_POD=$(kubectl get pods -n $NAMESPACE -l app=pytorch-job-api -o jsonpath='{.items[0].metadata.name}')
    if kubectl exec -n $NAMESPACE $API_POD -- curl -f http://localhost:8000/health &> /dev/null; then
        log_success "API ヘルスチェック OK"
    else
        log_warn "API ヘルスチェック失敗 - まだ起動中の可能性があります"
    fi
    
    log_success "動作確認完了"
}

# 使用方法表示
show_usage_info() {
    log_success "🎉 セットアップ完了！"
    echo ""
    echo "📊 デプロイ情報:"
    echo "  - Namespace: $NAMESPACE"
    echo "  - Web UI: http://$INGRESS_HOST"
    echo "  - Registry: $REGISTRY"
    echo ""
    echo "🌐 アクセス方法:"
    echo "  1. Ingress経由: http://$INGRESS_HOST"
    echo "  2. ポートフォワード: kubectl port-forward -n $NAMESPACE service/pytorch-job-frontend-service 8080:80"
    echo "     その後ブラウザで http://localhost:8080 にアクセス"
    echo ""
    echo "🔧 管理コマンド:"
    echo "  - ジョブ一覧: kubectl get pytorchjobs -n $NAMESPACE"
    echo "  - Pod一覧: kubectl get pods -n $NAMESPACE"
    echo "  - ログ確認: kubectl logs -f deployment/pytorch-job-api -n $NAMESPACE"
    echo "  - API直接テスト: kubectl port-forward -n $NAMESPACE service/pytorch-job-api-service 8000:80"
    echo ""
    echo "🧪 テスト方法:"
    echo "  curl http://$INGRESS_HOST/api/jobs"
    echo ""
    
    if [[ "$INGRESS_HOST" == *.local ]]; then
        echo "⚠️ 注意: ローカル環境の場合、/etc/hosts に以下を追加してください:"
        echo "  echo \"127.0.0.1 $INGRESS_HOST\" | sudo tee -a /etc/hosts"
        echo ""
    fi
}

# メイン実行
main() {
    log_info "PyTorch Job Launcher セットアップ開始"
    echo "========================================="
    
    check_prerequisites
    create_directories
    install_training_operator
    setup_namespace_rbac
    setup_storage
    create_configmaps
    create_backend_files
    create_frontend_files
    build_docker_images
    deploy_to_kubernetes
    verify_deployment
    show_usage_info
    
    log_success "全ての手順が完了しました！"
}

# スクリプト実行
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
                #!/bin/bash
# setup-pytorch-launcher.sh
# 小規模向け PyTorch Job Launcher 自動セットアップスクリプト

set -e

# 色付きログ用の関数
log_info() { echo -e "\033[1;34m[INFO]\033[0m $1"; }
log_success() { echo -e "\033[1;32m[SUCCESS]\033[0m $1"; }
log_warn() { echo -e "\033[1;33m[WARN]\033[0m $1"; }
log_error() { echo -e "\033[1;31m[ERROR]\033[0m $1"; }

# 設定
NAMESPACE=${NAMESPACE:-ml-training}
REGISTRY=${REGISTRY:-localhost:5000}
INGRESS_HOST=${INGRESS_HOST:-pytorch-jobs.local}
SKIP_IMAGES=${SKIP_IMAGES:-false}

log_info "🚀 PyTorch Job Launcher セット
