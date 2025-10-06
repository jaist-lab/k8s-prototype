#!/bin/bash

echo "=== Adding ArgoCD Helm Repository ==="
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update

# リポジトリ確認
helm search repo argo/argo-cd

echo "=== Installing ArgoCD with monitoring-control node restriction ==="
helm install argocd argo/argo-cd \
  --namespace argocd \
  --create-namespace \
  --wait --timeout=10m


echo "=== Configuring ArgoCD Server Service ==="
# Helm版では異なるサービス名を使用
kubectl patch svc argocd-server -n argocd -p '{"spec": {"type": "NodePort"}}'

echo "=== ArgoCD Server Access Information ==="
NODEPORT=$(kubectl get svc argocd-server -n argocd -o jsonpath='{.spec.ports[0].nodePort}')
CONTROL_PLANE_IP=$(kubectl get nodes -l node-role.kubernetes.io/control-plane -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')

echo "ArgoCD Server URL: https://$CONTROL_PLANE_IP:$NODEPORT"
echo "NodePort: $NODEPORT"

echo "=== Getting ArgoCD Initial Password ==="
# Helm版では異なるSecret名を使用
INITIAL_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d 2>/dev/null || echo "Secret not found")

if [ "$INITIAL_PASSWORD" = "Secret not found" ]; then
    echo "Trying alternative secret name for Helm installation..."
    INITIAL_PASSWORD=$(kubectl -n argocd get secret argocd-secret -o jsonpath="{.data.admin\.password}" | base64 -d 2>/dev/null || echo "Using default password")
    
    if [ "$INITIAL_PASSWORD" = "Using default password" ]; then
        echo "Using Helm chart default password retrieval..."
        kubectl -n argocd get pods -l app.kubernetes.io/name=argocd-server -o name | head -1 | xargs kubectl -n argocd logs | grep "admin password" || echo "Check ArgoCD server logs manually"
    fi
fi

echo "Username: admin"
echo "Password: $INITIAL_PASSWORD"
echo ""
echo "⚠️  This password should be changed after first login!"
echo "⚠️  If password not found, check: kubectl logs -n argocd -l app.kubernetes.io/name=argocd-server"

