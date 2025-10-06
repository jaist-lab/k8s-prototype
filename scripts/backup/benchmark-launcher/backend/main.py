from fastapi import FastAPI, HTTPException, BackgroundTasks
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from kubernetes import client, config
from kubernetes.client.rest import ApiException
import logging
import json
import os
from datetime import datetime
from typing import List, Optional, Dict, Any
from pathlib import Path

app = FastAPI(title="PyTorchJob Launcher & Optimum Benchmark API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Kubernetes client setup
try:
    config.load_incluster_config()
except:
    config.load_kube_config()

custom_api = client.CustomObjectsApi()
v1 = client.CoreV1Api()
batch_v1 = client.BatchV1Api()

class JobConfig(BaseModel):
    name: str
    model: str
    nodes: int = 2
    gpus_per_node: int = 4
    batch_size: int = 32
    sequence_length: int = 512
    max_steps: int = 1000
    namespace: str = "ml-training"
    node_selector: Optional[str] = None

class BenchmarkConfig(BaseModel):
    name: str
    benchmark_type: str  # inference, training, distributed-training, onnx
    model: str
    batch_sizes: List[int] = [1, 2, 4, 8]
    sequence_lengths: List[int] = [256, 512, 1024]
    iterations: int = 100
    warmup_runs: int = 10
    gpus_per_node: int = 4
    nodes: int = 1
    namespace: str = "ml-benchmark"

class JobResponse(BaseModel):
    id: str
    name: str
    status: str
    start_time: Optional[str] = None
    model: str
    nodes: int
    gpus_per_node: int
    job_type: str = "training"

class BenchmarkResponse(BaseModel):
    id: str
    name: str
    status: str
    benchmark_type: str
    start_time: Optional[str] = None
    model: str
    results: Optional[Dict[str, Any]] = None

class BenchmarkResult(BaseModel):
    benchmark_id: str
    timestamp: str
    model: str
    benchmark_type: str
    metrics: Dict[str, Any]
    system_info: Dict[str, Any]

@app.get("/health")
async def health():
    return {"status": "healthy", "features": ["pytorch-jobs", "optimum-benchmark"]}

@app.get("/api/gpu-status")
async def get_gpu_status():
    """GPU ノードの状況を取得"""
    try:
        nodes = v1.list_node(label_selector="node.kubernetes.io/instance-type=dlcsv1,node.kubernetes.io/instance-type=dlcsv2")
        gpu_status = []
        
        for node in nodes.items:
            node_info = {
                "name": node.metadata.name,
                "gpu_capacity": node.status.capacity.get("nvidia.com/gpu", "0"),
                "gpu_allocatable": node.status.allocatable.get("nvidia.com/gpu", "0"),
                "ready": any(condition.status == "True" for condition in node.status.conditions if condition.type == "Ready"),
                "taints": [{"key": taint.key, "value": taint.value, "effect": taint.effect} for taint in (node.spec.taints or [])]
            }
            gpu_status.append(node_info)
        
        return {"gpu_nodes": gpu_status}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

# PyTorchJob関連のエンドポイント
@app.post("/api/jobs", response_model=JobResponse)
async def launch_job(job_config: JobConfig):
    """PyTorchJobを起動"""
    try:
        # GPU専用ノード用の共通設定
        gpu_tolerations = [{
            "key": "dedicated",
            "operator": "Equal", 
            "value": "gpu-compute",
            "effect": "NoSchedule"
        }]
        
        # ノード選択設定
        node_selector = {}
        if job_config.node_selector:
            node_selector["kubernetes.io/hostname"] = job_config.node_selector
        
        # 共通のコンテナテンプレート
        container_template = {
            "name": "pytorch",
            "image": "pytorch/pytorch:2.1.0-cuda12.1-cudnn8-devel",
            "command": [
                "python", "-m", "torch.distributed.run",
                f"--nproc_per_node={job_config.gpus_per_node}",
                f"--nnodes={job_config.nodes}",
                "--node_rank=$(RANK)",
                "--master_addr=$(MASTER_ADDR)",
                "--master_port=23456",
                "/workspace/train_script.py"
            ],
            "env": [
                {"name": "MODEL_NAME", "value": job_config.model},
                {"name": "BATCH_SIZE", "value": str(job_config.batch_size)},
                {"name": "SEQUENCE_LENGTH", "value": str(job_config.sequence_length)},
                {"name": "MAX_STEPS", "value": str(job_config.max_steps)},
                {"name": "NCCL_DEBUG", "value": "INFO"}
            ],
            "resources": {
                "requests": {"nvidia.com/gpu": job_config.gpus_per_node},
                "limits": {"nvidia.com/gpu": job_config.gpus_per_node}
            },
            "volumeMounts": [{
                "name": "shared-storage",
                "mountPath": "/shared"
            }]
        }

        pytorch_job = {
            "apiVersion": "kubeflow.org/v1",
            "kind": "PyTorchJob",
            "metadata": {
                "name": job_config.name,
                "namespace": job_config.namespace,
                "labels": {
                    "app": "pytorch-job-launcher",
                    "job-type": "training"
                }
            },
            "spec": {
                "pytorchReplicaSpecs": {
                    "Master": {
                        "replicas": 1,
                        "restartPolicy": "OnFailure",
                        "template": {
                            "metadata": {
                                "labels": {"pytorch-job": job_config.name}
                            },
                            "spec": {
                                "tolerations": gpu_tolerations,
                                "nodeSelector": node_selector,
                                "containers": [container_template],
                                "volumes": [{
                                    "name": "shared-storage",
                                    "persistentVolumeClaim": {
                                        "claimName": "shared-pvc"
                                    }
                                }]
                            }
                        }
                    }
                }
            }
        }
        
        # Multi-node の場合は Worker を追加
        if job_config.nodes > 1:
            pytorch_job["spec"]["pytorchReplicaSpecs"]["Worker"] = {
                "replicas": job_config.nodes - 1,
                "restartPolicy": "OnFailure",
                "template": pytorch_job["spec"]["pytorchReplicaSpecs"]["Master"]["template"]
            }
        
        result = custom_api.create_namespaced_custom_object(
            group="kubeflow.org",
            version="v1",
            namespace=job_config.namespace,
            plural="pytorchjobs",
            body=pytorch_job
        )
        
        return JobResponse(
            id=result["metadata"]["name"],
            name=job_config.name,
            status="Pending",
            start_time=datetime.now().isoformat(),
            model=job_config.model,
            nodes=job_config.nodes,
            gpus_per_node=job_config.gpus_per_node,
            job_type="training"
        )
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))

# Optimum Benchmark関連のエンドポイント
@app.post("/api/benchmarks", response_model=BenchmarkResponse)
async def launch_benchmark(benchmark_config: BenchmarkConfig):
    """Optimum Benchmarkジョブを起動"""
    try:
        # ベンチマーク設定に基づいてコンフィグを選択
        config_map = {
            "inference": "llm-inference-benchmark.yaml",
            "training": "llm-training-benchmark.yaml", 
            "distributed-training": "distributed-training-benchmark.yaml",
            "onnx": "optimum-onnx-benchmark.yaml"
        }
        
        config_file = config_map.get(benchmark_config.benchmark_type, "llm-inference-benchmark.yaml")
        
        # GPU専用ノード用の共通設定
        gpu_tolerations = [{
            "key": "dedicated",
            "operator": "Equal",
            "value": "gpu-compute", 
            "effect": "NoSchedule"
        }]

        # Benchmarkジョブ定義
        benchmark_job = {
            "apiVersion": "batch/v1",
            "kind": "Job",
            "metadata": {
                "name": benchmark_config.name,
                "namespace": benchmark_config.namespace,
                "labels": {
                    "app": "optimum-benchmark",
                    "benchmark-type": benchmark_config.benchmark_type
                }
            },
            "spec": {
                "template": {
                    "metadata": {
                        "labels": {"benchmark-job": benchmark_config.name}
                    },
                    "spec": {
                        "serviceAccountName": "optimum-benchmark",
                        "tolerations": gpu_tolerations,
                        "restartPolicy": "Never",
                        "containers": [{
                            "name": "benchmark",
                            "image": "localhost:5000/optimum-benchmark:v1.0",
                            "command": ["python", "/workspace/scripts/run_benchmark.py"],
                            "args": [
                                f"/configs/{config_file}",
                                "/results"
                            ],
                            "env": [
                                {"name": "MODEL_NAME", "value": benchmark_config.model},
                                {"name": "BENCHMARK_TYPE", "value": benchmark_config.benchmark_type},
                                {"name": "CUDA_VISIBLE_DEVICES", "value": "0,1,2,3"}
                            ],
                            "resources": {
                                "requests": {"nvidia.com/gpu": benchmark_config.gpus_per_node},
                                "limits": {"nvidia.com/gpu": benchmark_config.gpus_per_node}
                            },
                            "volumeMounts": [
                                {
                                    "name": "benchmark-configs",
                                    "mountPath": "/configs"
                                },
                                {
                                    "name": "benchmark-results",
                                    "mountPath": "/results"
                                },
                                {
                                    "name": "model-cache",
                                    "mountPath": "/root/.cache"
                                }
                            ]
                        }],
                        "volumes": [
                            {
                                "name": "benchmark-configs",
                                "configMap": {
                                    "name": "optimum-benchmark-configs"
                                }
                            },
                            {
                                "name": "benchmark-results",
                                "persistentVolumeClaim": {
                                    "claimName": "benchmark-results-pvc"
                                }
                            },
                            {
                                "name": "model-cache",
                                "persistentVolumeClaim": {
                                    "claimName": "model-cache-pvc"
                                }
                            }
                        ]
                    }
                }
            }
        }
        
        result = batch_v1.create_namespaced_job(
            namespace=benchmark_config.namespace,
            body=benchmark_job
        )
        
        return BenchmarkResponse(
            id=result.metadata.name,
            name=benchmark_config.name,
            status="Running",
            benchmark_type=benchmark_config.benchmark_type,
            start_time=datetime.now().isoformat(),
            model=benchmark_config.model
        )
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))

@app.get("/api/benchmark-templates")
async def get_benchmark_templates():
    """利用可能なベンチマークテンプレートを取得"""
    return {
        "templates": [
            {
                "id": "inference",
                "name": "LLM Inference Benchmark",
                "description": "大規模言語モデルの推論性能を測定",
                "metrics": ["latency", "throughput", "memory", "energy"],
                "supported_models": ["microsoft/DialoGPT-medium", "microsoft/DialoGPT-large", "gpt2"]
            },
            {
                "id": "training", 
                "name": "LLM Training Benchmark",
                "description": "大規模言語モデルの訓練性能を測定",
                "metrics": ["latency", "throughput", "memory", "energy"],
                "supported_models": ["microsoft/DialoGPT-medium", "microsoft/DialoGPT-large"]
            },
            {
                "id": "distributed-training",
                "name": "Distributed Training Benchmark", 
                "description": "分散訓練性能を測定",
                "metrics": ["latency", "throughput", "memory", "energy", "scaling_efficiency"],
                "supported_models": ["microsoft/DialoGPT-large", "gpt2-large"]
            },
            {
                "id": "onnx",
                "name": "ONNX Runtime Benchmark",
                "description": "ONNX Runtime最適化性能を測定",
                "metrics": ["latency", "throughput", "memory"],
                "supported_models": ["microsoft/DialoGPT-medium", "distilbert-base-uncased"]
            }
        ]
    }

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
