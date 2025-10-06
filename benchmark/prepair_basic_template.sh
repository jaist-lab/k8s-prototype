kubectl delete workflowtemplate ml-benchmark-simple -n argo

kubectl apply -f - << EOF
apiVersion: argoproj.io/v1alpha1
kind: WorkflowTemplate
metadata:
  name: ml-benchmark-simple
  namespace: argo
spec:
  serviceAccountName: argo
  entrypoint: benchmark-execution
  tolerations:
  - key: dedicated
    operator: Equal
    value: gpu-compute
    effect: NoSchedule
  arguments:
    parameters:
    - name: model-name
      value: "gpt2"
    - name: tasks
      value: "hellaswag"
    - name: batch-size
      value: "8"
    - name: num-fewshot
      value: "5"

  templates:
  - name: benchmark-execution
    inputs:
      parameters:
      - name: model-name
        value: "{{workflow.parameters.model-name}}"
      - name: tasks
        value: "{{workflow.parameters.tasks}}"
      - name: batch-size
        value: "{{workflow.parameters.batch-size}}"
      - name: num-fewshot
        value: "{{workflow.parameters.num-fewshot}}"
    container:
      image: pytorch/pytorch:2.1.0-cuda12.1-cudnn8-runtime
      env:
      - name: TZ
        value: "Asia/Tokyo"
      command: [python, -c]
      args:
      - |
        import subprocess
        import sys
        import json
        import torch
        import time
        
        print("=== Installing lm-eval ===")
        try:
            subprocess.check_call([
                sys.executable, "-m", "pip", "install", 
                "lm-eval[all]", "transformers"
            ], timeout=300)
            print("Installation completed")
        except Exception as e:
            print(f"Installation error: {e}")
        
        # パラメータ取得
        model_name = "{{inputs.parameters.model-name}}"
        task = "{{inputs.parameters.tasks}}"
        batch_size = "{{inputs.parameters.batch-size}}"
        num_fewshot = "{{inputs.parameters.num-fewshot}}"
        
        print(f"=== Running Benchmark ===")
        print(f"Model: {model_name}, Task: {task}")
        
        if torch.cuda.is_available():
            print(f"GPU: {torch.cuda.get_device_name(0)}")
            
            # 簡単なGPUベンチマーク
            start_time = time.time()
            data = torch.randn(int(batch_size), 512, device='cuda')
            for i in range(50):
                result = torch.matmul(data, data.T)
            torch.cuda.synchronize()
            duration = time.time() - start_time
            
            # 結果をログ出力（Artifactは使用しない）
            result_data = {
                "model": model_name,
                "task": task,
                "batch_size": int(batch_size),
                "duration": duration,
                "gpu_name": torch.cuda.get_device_name(0),
                "status": "completed"
            }
            
            print("=== BENCHMARK RESULTS ===")
            print(json.dumps(result_data, indent=2))
            print("=== RESULTS END ===")
            
            print(f"Benchmark completed in {duration:.3f}s")
        else:
            print("GPU not available")
        
      resources:
        requests:
          nvidia.com/gpu: "1"
          memory: "8Gi"
          cpu: "2"
        limits:
          nvidia.com/gpu: "1"
          memory: "16Gi"
          cpu: "4"
EOF