#!/usr/bin/env python3
import os
import sys
import yaml
import json
import subprocess
from pathlib import Path
from datetime import datetime

def run_optimum_benchmark(config_path, output_dir):
    """Optimum benchmarkを実行し、結果を保存"""

    # 出力ディレクトリ作成
    Path(output_dir).mkdir(parents=True, exist_ok=True)

    # タイムスタンプ付きの結果ディレクトリ
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    result_dir = Path(output_dir) / f"benchmark_{timestamp}"
    result_dir.mkdir(exist_ok=True)

    try:
        # Optimum benchmark実行
        cmd = [
            "python", "-m", "optimum_benchmark.cli",
            "--config", config_path,
            "--output", str(result_dir)
        ]

        print(f"Running command: {' '.join(cmd)}")
        result = subprocess.run(cmd, capture_output=True, text=True, check=True)

        # 結果の要約作成
        summary = {
            "timestamp": timestamp,
            "config": config_path,
            "status": "success",
            "stdout": result.stdout,
            "stderr": result.stderr
        }

        # 結果をJSON形式で保存
        with open(result_dir / "summary.json", "w") as f:
            json.dump(summary, f, indent=2)

        print(f"Benchmark completed successfully. Results saved to {result_dir}")
        return True

    except subprocess.CalledProcessError as e:
        error_summary = {
            "timestamp": timestamp,
            "config": config_path,
            "status": "failed",
            "error": str(e),
            "stdout": e.stdout,
            "stderr": e.stderr
        }

        with open(result_dir / "error.json", "w") as f:
            json.dump(error_summary, f, indent=2)

        print(f"Benchmark failed: {e}")
        return False

def main():
    if len(sys.argv) != 3:
        print("Usage: python run_benchmark.py <config_path> <output_dir>")
        sys.exit(1)

    config_path = sys.argv[1]
    output_dir = sys.argv[2]

    success = run_optimum_benchmark(config_path, output_dir)
    sys.exit(0 if success else 1)

if __name__ == "__main__":
    main()
