# レジストリ設定
REGISTRY="localhost:5000"

# ファイル構造確認
echo "=== ファイル構造確認 ==="
find . -name "*.Containerfile" -o -name "Dockerfile" -o -name "requirements.txt"

# ビルド前テスト（簡単なイメージで動作確認）
echo "=== ビルド前テスト ==="
cd docker
cat > test.Containerfile << 'EOF'
FROM alpine:latest
RUN echo "BuildKit test successful!" > /test.txt
CMD cat /test.txt
EOF

buildctl build \
  --frontend=dockerfile.v0 \
  --local=context=. \
  --local=dockerfile=. \
  --opt=filename=test.Containerfile \
  --output=type=image,name=buildkit-test:latest

if [ $? -eq 0 ]; then
    echo "✓ BuildKit動作確認完了"
    rm test.Containerfile
else
    echo "Error: BuildKit test failed"
    exit 1
fi

cd ..

echo "=== containerd/buildkit環境でのイメージビルド ==="

# 1. Optimum Benchmark イメージビルド
echo "Building Optimum Benchmark image..."
buildctl build \
  --frontend=dockerfile.v0 \
  --local=context=./docker \
  --local=dockerfile=./docker \
  --opt=filename=optimum-benchmark.Containerfile \
  --output="type=image,name=${REGISTRY}/optimum-benchmark:v1.0,push=true"

if [ $? -ne 0 ]; then
    echo "Error: Optimum Benchmark image build failed"
    exit 1
fi
echo "✓ Optimum Benchmark image built successfully"

# 2. Backend APIイメージビルド
echo "Building Backend API image..."
buildctl build \
  --frontend=dockerfile.v0 \
  --local=context=./backend \
  --local=dockerfile=./backend \
  --opt=filename=Dockerfile \
  --output="type=image,name=${REGISTRY}/pytorch-job-api:v2.0,push=true"

if [ $? -ne 0 ]; then
    echo "Error: Backend API image build failed"
    exit 1
fi
echo "✓ Backend API image built successfully"

# 3. Frontendイメージビルド
echo "Building Frontend image..."
buildctl build \
  --frontend=dockerfile.v0 \
  --local=context=./frontend \
  --local=dockerfile=./frontend \
  --opt=filename=Dockerfile \
  --output="type=image,name=${REGISTRY}/pytorch-job-frontend:v2.0,push=true"

if [ $? -ne 0 ]; then
    echo "Error: Frontend image build failed"
    exit 1
fi
echo "✓ Frontend image built successfully"
echo ""
echo "=== イメージビルド完了 ==="
echo "Built and pushed images:"
echo "  ${REGISTRY}/optimum-benchmark:v1.0"
echo "  ${REGISTRY}/pytorch-job-api:v2.0" 
echo "  ${REGISTRY}/pytorch-job-frontend:v2.0"

# containerdでのイメージ確認
echo ""
echo "=== ビルドしたイメージの確認 ==="
sudo ctr images list | grep -E "(optimum-benchmark|pytorch-job)" || {
    echo "Warning: Images not found in containerd"
    echo "Images may have been pushed to registry but not cached locally"
}

# レジストリ確認（レジストリが稼働している場合）
echo ""
echo "=== レジストリ確認 ==="
if curl -s http://${REGISTRY}/v2/_catalog > /dev/null 2>&1; then
    echo "✓ Registry accessible at ${REGISTRY}"
    curl -s http://${REGISTRY}/v2/_catalog | python3 -m json.tool 2>/dev/null || echo "Registry catalog query successful"
else
    echo "⚠ Registry not accessible at ${REGISTRY}"
    echo "If using a different registry, update REGISTRY variable"
fi
