#!/bin/bash
# 从 vm01 复制 NFS 二进制文件并测试挂载

echo "=== 复制 mount.nfs ==="
sudo cp /tmp/mount.nfs /usr/sbin/
sudo cp /tmp/showmount /usr/sbin/
sudo ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs
sudo ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs4
sudo chmod +x /usr/sbin/mount.nfs /usr/sbin/showmount /sbin/mount.nfs

echo "=== 测试挂载 ==="
sudo mkdir -p /data/share
sudo mount -t nfs 192.168.0.122:/data/nfs /data/share 2>&1

echo ""
echo "=== 挂载状态 ==="
df -h | grep /data/share || echo "未挂载"

echo ""
echo "=== 配置 fstab ==="
if ! grep -q /data/share /etc/fstab; then
    echo "192.168.0.122:/data/nfs /data/share nfs defaults,_netdev 0 0" | sudo tee -a /etc/fstab
fi

echo "=== 完成 ==="
