FROM pytorch/pytorch:2.1.0-cuda12.1-cudnn8-devel

# 非対話的インストールのための環境変数設定
ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Asia/Tokyo

# システム依存パッケージのインストール（非対話的）
RUN apt-get update && apt-get install -y \
    git \
    curl \
    wget \
    build-essential \
    cmake \
    ninja-build \
    libopenmpi-dev \
    tzdata \
    && ln -fs /usr/share/zoneinfo/${TZ} /etc/localtime \
    && echo ${TZ} > /etc/timezone \
    && dpkg-reconfigure --frontend noninteractive tzdata \
    && rm -rf /var/lib/apt/lists/*

# Python依存関係のインストール
RUN pip install --no-cache-dir \
    optimum-benchmark[all] \
    transformers>=4.36.0 \
    datasets>=2.14.0 \
    accelerate>=0.24.0 \
    bitsandbytes>=0.41.0 \
    scipy \
    scikit-learn \
    matplotlib \
    seaborn \
    plotly \
    jupyter \
    tensorboard

# ONNX Runtime GPU版のインストール
RUN pip install --no-cache-dir onnxruntime-gpu

# DeepSpeed のインストール
RUN pip install --no-cache-dir deepspeed

# 作業ディレクトリ設定
WORKDIR /workspace

# ベンチマークスクリプト配置
COPY scripts/ /workspace/scripts/
RUN chmod +x /workspace/scripts/*.py

# 非rootユーザー作成
RUN useradd -m -u 1000 benchuser
RUN chown -R benchuser:benchuser /workspace
USER benchuser

# エントリーポイント設定
ENTRYPOINT ["python", "-m", "optimum_benchmark.cli"]
