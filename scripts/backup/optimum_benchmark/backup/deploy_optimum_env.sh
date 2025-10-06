# Optimum Benchmark環境のデプロイ手順

# 1. 既存環境の削除（上記cleanup_existing_jupyter.shを実行）

# 2. 新しい環境のデプロイ
echo "=== Optimum Benchmark環境のデプロイ ==="
kubectl apply -f optimum-jupyter-deployment.yaml

# 3. デプロイ状況の確認
echo -e "\n=== デプロイ状況確認 ==="
kubectl get all -n optimum-benchmark

# 4. Pod起動を待機
echo -e "\n=== Pod起動待機 ==="
kubectl wait --for=condition=Ready pod -l app=optimum-jupyter -n optimum-benchmark --timeout=1200s

# 5. GPU割り当て確認とToleration確認
echo -e "\n=== GPU割り当て確認 ==="
kubectl describe pods -n optimum-benchmark | grep -A 10 -B 5 nvidia.com/gpu

echo -e "\n=== Toleration確認 ==="
kubectl get pods -n optimum-benchmark -o jsonpath='{.items[*].spec.tolerations}' | jq .

echo -e "\n=== Pod配置ノード確認 ==="
kubectl get pods -n optimum-benchmark -o wide

# 6. ログ確認（初回起動確認）
echo -e "\n=== 初回起動ログ確認 ==="
kubectl logs -n optimum-benchmark -l app=optimum-jupyter --tail=50

# 7. サービス確認
echo -e "\n=== サービス確認 ==="
kubectl get svc -n optimum-benchmark
echo -e "\nJupyter アクセス URL: http://172.16.100.14:30888"
echo "TensorBoard アクセス URL: http://172.16.100.14:30006"

# 8. 接続テスト
echo -e "\n=== 接続テスト ==="
curl -I http://172.16.100.14:30888/api || echo "Jupyter起動中..."

# 9. GPU確認コマンド（Pod内で実行）
echo -e "\n=== GPU確認（Pod内） ==="
kubectl exec -n optimum-benchmark -it deployment/optimum-jupyter -- nvidia-smi