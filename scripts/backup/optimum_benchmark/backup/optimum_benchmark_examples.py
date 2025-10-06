# optimum_benchmark_examples.py
# Optimum Benchmarkの実行サンプル

import os
import json
import time
from pathlib import Path

# 1. 基本的なベンチマーク実行
def run_basic_benchmark():
    """
    基本的なOptimum Benchmarkの実行例
    """
    from optimum_benchmark import Benchmark, BenchmarkConfig, InferenceConfig, PyTorchConfig
    
    # ベンチマーク設定
    config = BenchmarkConfig(
        name="bert-base-benchmark",
        scenario=InferenceConfig(
            memory=True,
            energy=True,
            latency=True,
            throughput=True,
            input_shapes={"batch_size": [1, 2, 4, 8], "sequence_length": [128, 256, 512]}
        ),
        backend=PyTorchConfig(
            model="bert-base-uncased",
            device="cuda",
            device_ids=[0],  # 最初のGPUを使用
            torch_dtype="float16",  # メモリ効率化
            no_weights_loading=False
        )
    )
    
    # ベンチマーク実行
    benchmark = Benchmark(config)
    report = benchmark.run()
    
    # 結果保存
    results_dir = Path("/workspace/results")
    results_dir.mkdir(exist_ok=True)
    
    with open(results_dir / "bert_benchmark_report.json", "w") as f:
        json.dump(report, f, indent=2)
    
    print("✅ BERT基本ベンチマーク完了")
    return report

# 2. 複数モデル比較ベンチマーク
def run_model_comparison():
    """
    複数モデルの性能比較
    """
    models = [
        "bert-base-uncased",
        "distilbert-base-uncased", 
        "roberta-base"
    ]
    
    results = {}
    
    for model_name in models:
        print(f"🔄 {model_name} ベンチマーク開始...")
        
        config = BenchmarkConfig(
            name=f"{model_name}-comparison",
            scenario=InferenceConfig(
                memory=True,
                latency=True,
                throughput=True,
                input_shapes={"batch_size": [1, 4, 8], "sequence_length": [128, 256]}
            ),
            backend=PyTorchConfig(
                model=model_name,
                device="cuda",
                device_ids=[0],
                torch_dtype="float16"
            )
        )
        
        benchmark = Benchmark(config)
        report = benchmark.run()
        results[model_name] = report
        
        print(f"✅ {model_name} 完了")
    
    # 比較結果保存
    with open("/workspace/results/model_comparison.json", "w") as f:
        json.dump(results, f, indent=2)
    
    return results

# 3. ONNX Runtime最適化ベンチマーク
def run_onnx_optimization():
    """
    ONNX Runtime最適化によるベンチマーク
    """
    from optimum_benchmark import ONNXRuntimeConfig
    
    # PyTorchベースライン
    pytorch_config = BenchmarkConfig(
        name="pytorch-baseline",
        scenario=InferenceConfig(
            memory=True,
            latency=True,
            throughput=True,
            input_shapes={"batch_size": [1, 4, 8], "sequence_length": [128]}
        ),
        backend=PyTorchConfig(
            model="bert-base-uncased",
            device="cuda",
            torch_dtype="float16"
        )
    )
    
    # ONNX Runtime最適化
    onnx_config = BenchmarkConfig(
        name="onnx-optimized",
        scenario=InferenceConfig(
            memory=True,
            latency=True,
            throughput=True,
            input_shapes={"batch_size": [1, 4, 8], "sequence_length": [128]}
        ),
        backend=ONNXRuntimeConfig(
            model="bert-base-uncased",
            device="cuda",
            provider="CUDAExecutionProvider",
            provider_options={"device_id": 0}
        )
    )
    
    results = {}
    
    # PyTorchベンチマーク
    print("🔄 PyTorchベースライン実行...")
    pytorch_benchmark = Benchmark(pytorch_config)
    results["pytorch"] = pytorch_benchmark.run()
    
    # ONNX Runtimeベンチマーク
    print("🔄 ONNX Runtime最適化実行...")
    onnx_benchmark = Benchmark(onnx_config)
    results["onnx"] = onnx_benchmark.run()
    
    # 結果保存
    with open("/workspace/results/pytorch_vs_onnx.json", "w") as f:
        json.dump(results, f, indent=2)
    
    print("✅ PyTorch vs ONNX Runtime比較完了")
    return results

# 4. カスタムベンチマーク（GPU使用率監視付き）
def run_custom_gpu_benchmark():
    """
    GPU使用率を監視しながらのカスタムベンチマーク
    """
    import torch
    import GPUtil
    import threading
    import time
    from datetime import datetime
    
    # GPU監視関数
    def monitor_gpu(duration, interval=1):
        gpu_stats = []
        start_time = time.time()
        
        while time.time() - start_time < duration:
            gpus = GPUtil.getGPUs()
            if gpus:
                gpu = gpus[0]  # 最初のGPUを監視
                gpu_stats.append({
                    "timestamp": datetime.now().isoformat(),
                    "gpu_util": gpu.load * 100,
                    "memory_util": gpu.memoryUtil * 100,
                    "memory_used": gpu.memoryUsed,
                    "memory_total": gpu.memoryTotal,
                    "temperature": gpu.temperature
                })
            time.sleep(interval)
        
        return gpu_stats
    
    # ベンチマーク設定
    config = BenchmarkConfig(
        name="gpu-monitored-benchmark",
        scenario=InferenceConfig(
            memory=True,
            latency=True,
            throughput=True,
            input_shapes={"batch_size": [1, 2, 4, 8, 16], "sequence_length": [128, 256, 512]}
        ),
        backend=PyTorchConfig(
            model="bert-large-uncased",  # より大きなモデルでGPU負荷増加
            device="cuda",
            torch_dtype="float16"
        )
    )
    
    # GPU監視開始
    print("🔄 GPU監視付きベンチマーク開始...")
    benchmark = Benchmark(config)
    
    # 監視スレッド開始
    monitor_duration = 300  # 5分間監視
    monitor_thread = threading.Thread(
        target=lambda: monitor_gpu(monitor_duration),
        daemon=True
    )
    monitor_thread.start()
    
    # ベンチマーク実行
    start_time = time.time()
    report = benchmark.run()
    execution_time = time.time() - start_time
    
    # 結果保存
    results = {
        "benchmark_report": report,
        "execution_time": execution_time,
        "gpu_monitoring": "GPU stats collected during execution"
    }
    
    with open("/workspace/results/gpu_monitored_benchmark.json", "w") as f:
        json.dump(results, f, indent=2)
    
    print(f"✅ GPU監視付きベンチマーク完了 (実行時間: {execution_time:.2f}秒)")
    return results

# 5. バッチサイズ最適化ベンチマーク
def run_batch_size_optimization():
    """
    最適なバッチサイズを見つけるベンチマーク
    """
    batch_sizes = [1, 2, 4, 8, 16, 32, 64]
    sequence_length = 128
    
    results = {}
    
    for batch_size in batch_sizes:
        print(f"🔄 バッチサイズ {batch_size} テスト中...")
        
        try:
            config = BenchmarkConfig(
                name=f"batch-size-{batch_size}",
                scenario=InferenceConfig(
                    memory=True,
                    latency=True,
                    throughput=True,
                    input_shapes={
                        "batch_size": [batch_size], 
                        "sequence_length": [sequence_length]
                    }
                ),
                backend=PyTorchConfig(
                    model="bert-base-uncased",
                    device="cuda",
                    torch_dtype="float16"
                )
            )
            
            benchmark = Benchmark(config)
            report = benchmark.run()
            results[f"batch_size_{batch_size}"] = report
            
            print(f"✅ バッチサイズ {batch_size} 完了")
            
        except Exception as e:
            print(f"❌ バッチサイズ {batch_size} でエラー: {e}")
            results[f"batch_size_{batch_size}"] = {"error": str(e)}
    
    # 結果保存と分析
    with open("/workspace/results/batch_size_optimization.json", "w") as f:
        json.dump(results, f, indent=2)
    
    print("✅ バッチサイズ最適化完了")
    return results

# 使用例とメイン実行関数
def main():
    """
    メイン実行関数
    """
    print("🚀 Optimum Benchmark開始")
    print("=" * 50)
    
    # 結果ディレクトリ作成
    results_dir = Path("/workspace/results")
    results_dir.mkdir(exist_ok=True)
    
    # GPU確認
    import torch
    print(f"🔍 GPU確認:")
    print(f"  CUDA利用可能: {torch.cuda.is_available()}")
    print(f"  GPU数: {torch.cuda.device_count()}")
    if torch.cuda.is_available():
        print(f"  使用GPU: {torch.cuda.get_device_name(0)}")
    print("=" * 50)
    
    # 各ベンチマーク実行
    benchmarks = [
        ("基本ベンチマーク", run_basic_benchmark),
        ("モデル比較", run_model_comparison),
        ("ONNX最適化", run_onnx_optimization),
        ("バッチサイズ最適化", run_batch_size_optimization),
        # ("GPU監視付き", run_custom_gpu_benchmark),  # 時間がかかるため最後
    ]
    
    for name, func in benchmarks:
        try:
            print(f"\n🔄 {name}開始...")
            result = func()
            print(f"✅ {name}完了")
        except Exception as e:
            print(f"❌ {name}でエラー: {e}")
    
    print("\n🎉 全ベンチマーク完了!")
    print(f"📊 結果は /workspace/results/ に保存されました")

if __name__ == "__main__":
    main()