# ベースイメージの選択
FROM pytorch/pytorch:2.1.0-cuda12.1-cudnn8-devel

# 環境変数TZをJST-9に設定
ENV TZ=Asia/Tokyo

# 日本語環境とベンチマークツールのためのパッケージインストール
RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    fonts-noto-cjk \
    git \
    build-essential \
    cmake \
    libssl-dev \
    libffi-dev \
    curl \
    tzdata \
    && rm -rf /var/lib/apt/lists/*

# GPUベンチマークツールのインストール
WORKDIR /opt
RUN git clone https://github.com/wilicc/gpu-burn.git && \
    cd gpu-burn && \
    make && \
    mv gpu_burn /usr/local/bin/ && \
    cd .. && \
    rm -rf gpu-burn
    
RUN pip install --no-cache-dir \
    jupyterlab \
    matplotlib \
    seaborn \
    pandas \
    numpy \
    optimum-benchmark \
    nvidia-ml-py

# GPU Dashboardのインストール
RUN pip install --no-cache-dir gputop

# 日本語フォントとJupyter設定の調整
COPY ./jupyter_config.py /root/.jupyter/jupyter_notebook_config.py
COPY ./matplotlibrc /root/.config/matplotlib/matplotlibrc
ENV LANG=ja_JP.UTF-8 \
    LC_ALL=ja_JP.UTF-8

# Jupyter Notebookの作業ディレクトリを設定
WORKDIR /workspace

# ポート設定
EXPOSE 8888

# コンテナ起動時にJupyter Notebookを起動
CMD ["jupyter-lab", "--ip=0.0.0.0", "--port=8888", "--allow-root", "--notebook-dir=/workspace", "--no-browser", "--ServerApp.token=''", "--ServerApp.password=''", "--ServerApp.allow_remote_access=True", "--ServerApp.disable_check_xsrf=True"]