# Pod 状況確認
kubectl get pods -n ml-training

# サービス確認
kubectl get services -n ml-training

# Ingress確認
kubectl get ingress -n ml-training

# /etc/hosts にエントリ追加（ローカル環境の場合）
echo "127.0.0.1 pytorch-jobs.local" | sudo tee -a /etc/hosts

# ポートフォワード（Ingressない場合）
kubectl port-forward -n ml-training service/pytorch-job-frontend-service 8080:80
