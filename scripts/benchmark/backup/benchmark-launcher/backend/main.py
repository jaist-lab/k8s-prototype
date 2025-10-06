from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from kubernetes import client, config
from kubernetes.client.rest import ApiException
import logging
from datetime import datetime
from typing import List, Optional

app = FastAPI(title="PyTorchJob Launcher API")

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
    return {"status": "healthy"}

@app.post("/api/jobs", response_model=JobResponse)
async def launch_job(job_config: JobConfig):
    try:
        # GPU使用時の設定
        if job_config.gpus_per_node > 0:
            # GPU Taint対応のtoleration設定
            tolerations = [
                {
                    "key": "dedicated",
                    "operator": "Equal",
                    "value": "gpu-compute",
                    "effect": "NoSchedule"
                }
            ]
            resources = {
                "requests": {
                    "nvidia.com/gpu": job_config.gpus_per_node,
                    "memory": "16Gi",
                    "cpu": "8"
                },
                "limits": {
                    "nvidia.com/gpu": job_config.gpus_per_node,
                    "memory": "32Gi",
                    "cpu": "16"
                }
            }
            # GPUノード選択
            node_selector = {
                "nvidia.com/gpu.present": "true"
            }
            # プライベートレジストリのPyTorchイメージ使用
            image = "master:32500/pytorch-gpu:2.1.0-cuda12.1"
        else:
            tolerations = []
            resources = {
                "requests": {"memory": "2Gi", "cpu": "1"},
                "limits": {"memory": "4Gi", "cpu": "2"}
            }
            node_selector = {}
            # プライベートレジストリの軽量イメージ使用
            image = "master:32500/pytorch-cpu:2.1.0"
        
        pytorch_job = {
            "apiVersion": "kubeflow.org/v1",
            "kind": "PyTorchJob",
            "metadata": {
                "name": job_config.name,
                "namespace": job_config.namespace,
                "labels": {
                    "app": "pytorch-job-launcher",
                    "gpu-enabled": "true" if job_config.gpus_per_node > 0 else "false"
                }
            },
            "spec": {
                "pytorchReplicaSpecs": {
                    "Master": {
                        "replicas": 1,
                        "restartPolicy": "OnFailure",
                        "template": {
                            "spec": {
                                "tolerations": tolerations,
                                "nodeSelector": node_selector,
                                "containers": [{
                                    "name": "pytorch",
                                    "image": image,
                                    "command": [
                                        "python", "-c", '''
import torch
import sys
import time
import os

print(f"PyTorch version: {torch.__version__}")
print(f"CUDA available: {torch.cuda.is_available()}")
print(f"CUDA device count: {torch.cuda.device_count()}")

if torch.cuda.is_available():
    for i in range(torch.cuda.device_count()):
        print(f"GPU {i}: {torch.cuda.get_device_name(i)}")

model_name = os.environ.get("MODEL_NAME", "test-model")
batch_size = int(os.environ.get("BATCH_SIZE", "32"))
max_steps = int(os.environ.get("MAX_STEPS", "100"))

print(f"Model: {model_name}")
print(f"Batch size: {batch_size}")
print(f"Max steps: {max_steps}")

# GPU/CPUベンチマーク実行
device = "cuda" if torch.cuda.is_available() else "cpu"
print(f"Using device: {device}")

for step in range(max_steps):
    tensor_size = 1024 if device == "cuda" else 256
    x = torch.randn(batch_size, tensor_size, device=device)
    y = torch.nn.functional.relu(x)
    z = torch.mm(y, y.T)
    loss = torch.mean(z)
    
    if step % 10 == 0:
        print(f"Step {step}/{max_steps} - Loss: {loss:.4f} - Device: {device}")
        if device == "cuda":
            print(f"GPU Memory: {torch.cuda.memory_allocated()/1024**3:.2f}GB")
            print(f"GPU Utilization: {torch.cuda.utilization()}%")
    
    time.sleep(0.1)

print("Benchmark completed successfully!")
                                        '''
                                    ],
                                    "env": [
                                        {"name": "MODEL_NAME", "value": job_config.model},
                                        {"name": "BATCH_SIZE", "value": str(job_config.batch_size)},
                                        {"name": "MAX_STEPS", "value": str(job_config.max_steps)},
                                        {"name": "CUDA_VISIBLE_DEVICES", "value": ",".join(map(str, range(job_config.gpus_per_node)))}
                                    ],
                                    "resources": resources
                                }]
                            }
                        }
                    }
                }
            }
        }
        
        # nodeSelector が空の場合は削除
        if not node_selector:
            del pytorch_job["spec"]["pytorchReplicaSpecs"]["Master"]["template"]["spec"]["nodeSelector"]
        
        # マルチノード設定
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
            status="Running",
            start_time=datetime.now().isoformat(),
            model=job_config.model,
            nodes=job_config.nodes,
            gpus_per_node=job_config.gpus_per_node
        )
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))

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
            
            labels = job["metadata"].get("labels", {})
            
            job_list.append(JobResponse(
                id=job["metadata"]["name"],
                name=job["metadata"]["name"],
                status=job_status,
                start_time=job["metadata"].get("creationTimestamp"),
                model=labels.get("model", "unknown"),
                nodes=1,
                gpus_per_node=4 if labels.get("gpu-enabled") == "true" else 0
            ))
        
        return job_list
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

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
        return {"message": f"Job {job_name} deleted successfully"}
    except Exception as e:
        raise HTTPException(status_code=404, detail=str(e))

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
        return {"logs": f"Logs not available: {e.reason}"}

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
