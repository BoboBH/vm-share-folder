#!/bin/bash
# NFS 挂载测试脚本
echo "=== 测试 NFS 挂载 ==="

# 创建挂载点
sudo mkdir -p /data/share

# 尝试挂载
echo "尝试挂载 NFS..."
sudo mount -t nfs 192.168.0.122:/data/nfs /data/share 2>&1

# 检查结果
echo ""
echo "=== 挂载结果 ==="
df -h | grep /data/share && echo "挂载成功!" || echo "挂载失败"
