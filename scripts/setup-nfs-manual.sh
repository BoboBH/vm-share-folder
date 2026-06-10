#!/bin/bash
# 手动 NFS 配置脚本（不依赖 apt）
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

NFS_SERVER="192.168.0.122"
NFS_SERVER_DIR="/data/nfs"
LOCAL_MOUNT_POINT="/data/share"

log_info "=== 手动 NFS 客户端配置 ==="

# 检查文件是否已从 vm01 复制过来
if [ ! -f /tmp/mount.nfs ]; then
    log_error "缺少 mount.nfs 文件，请先从 vm01 复制"
    log_info "在本地执行: scp bobo@192.168.0.122:/usr/sbin/mount.nfs /tmp/"
    exit 1
fi

log_info "安装 NFS 工具..."
sudo cp /tmp/mount.nfs /usr/sbin/
sudo cp /tmp/showmount /usr/sbin/ 2>/dev/null || true
sudo ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs
sudo ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs4
sudo chmod +x /usr/sbin/mount.nfs /sbin/mount.nfs

log_info "创建挂载点: $LOCAL_MOUNT_POINT"
sudo mkdir -p "$LOCAL_MOUNT_POINT"

# 检查并清理现有目录
if [ "$(ls -A "$LOCAL_MOUNT_POINT" 2>/dev/null)" ]; then
    log_warn "目录中存在文件，需要删除"
    ls -la "$LOCAL_MOUNT_POINT"
    echo -e "${YELLOW}是否删除目录并继续？(输入 'yes' 确认): ${NC}"
    read -r RESPONSE
    if [ "$RESPONSE" != "yes" ]; then
        log_error "用户取消操作"
        exit 1
    fi
    sudo umount "$LOCAL_MOUNT_POINT" 2>/dev/null || true
    sudo rm -rf "$LOCAL_MOUNT_POINT"
    sudo mkdir -p "$LOCAL_MOUNT_POINT"
fi

# 配置 fstab
log_info "配置自动挂载..."
if ! grep -q "$LOCAL_MOUNT_POINT" /etc/fstab 2>/dev/null; then
    echo "$NFS_SERVER:$NFS_SERVER_DIR $LOCAL_MOUNT_POINT nfs defaults,_netdev 0 0" | sudo tee -a /etc/fstab
    log_info "fstab 配置完成"
fi

# 执行挂载
log_info "执行挂载..."
sudo mount -t nfs "$NFS_SERVER:$NFS_SERVER_DIR" "$LOCAL_MOUNT_POINT"

# 验证
log_info "挂载状态:"
df -h | grep "$LOCAL_MOUNT_POINT" && log_info "挂载成功!" || log_warn "未检测到挂载"

log_info "=== 配置完成 ==="
