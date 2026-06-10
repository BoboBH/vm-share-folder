#!/bin/bash
# 验证 NFS 读写权限

echo "=== 写入测试 ==="
echo "Test from $(hostname) at $(date)" | sudo tee /data/share/test_$(hostname).txt > /dev/null
echo "文件已创建"

echo ""
echo "=== 目录内容 ==="
ls -la /data/share/

echo ""
echo "=== 读取测试文件 ==="
cat /data/share/test_*.txt

echo ""
echo "=== 验证完成 ==="
