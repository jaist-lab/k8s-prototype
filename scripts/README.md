# Install scripts 2025/09/18

## 次の順で実行する.

### 1.kubernetes 基本部
- ./deploy.sh

### 2.GPU管理
- ./DCGM_deploy.sh

```bash  
	# 以下の処理を順次実行する
	DCGM/
		step1.check_environment.sh
		step2.GPU_node_prepear.sh
		step3.create_namespace.sh
		step4.Install_gpu_operator.sh
		step5.check_after_install.sh
		step6.dcgm_exporter.sh
		step7.test_workload.sh
```
### 3.Node (GPU処理専用化）
- ./nodesetup.sh

```bash
	nodesetup/
		step1.check_environment.sh
		step2.setup_taint_gpu_node.sh
		step3.move_pods_from_gpu_nodes.sh
		step4.post_check_environment.sh
```

### 4.monitoring環境設定
- ./monitoring.sh
