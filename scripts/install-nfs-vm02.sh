#!/bin/bash
# 安装 NFS 工具并挂载

# 安装工具
sudo cp /tmp/mount.nfs /usr/sbin/
sudo cp /tmp/showmount /usr/sbin/
sudo ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs
sudo ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs4
sudo chmod +x /usr/sbin/mount.nfs /sbin/mount.nfs /usr/sbin/showmount

# 创建挂载点
sudo mkdir -p /data/share

# 尝试挂载
echo "Attempting mount..."
sudo mount -t nfs 192.168.0.122:/data/nfs /data/share 2>&1

# 检查结果
echo ""
echo "Mount status:"
df -h | grep /data/share && echo "OK - Mount successful!" || echo "FAIL - Mount failed"

# 配置 fstab
if ! grep -q /data/share /etc/fstab 2>/dev/null; then
    echo "192.168.0.122:/data/nfs /data/share nfs defaults,_netdev 0 0" | sudo tee -a /etc/fstab
    echo "fstab configured"
fi

echo "Done!"
