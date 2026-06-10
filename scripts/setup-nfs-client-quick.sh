#!/bin/bash
# 快速 NFS 客户端配置脚本（跳过 apt update）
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

log_info "=== 快速 NFS 客户端配置 ==="
log_info "NFS 服务器: $NFS_SERVER"

# 检查 nfs-common 是否安装
if ! command -v showmount &> /dev/null; then
    log_warn "nfs-common 未完全安装，尝试安装..."
    apt-get -o Acquire::http::Proxy=false -o Acquire::https::Proxy=false install -y nfs-common || log_warn "安装失败，继续..."
fi

# 创建挂载点
log_info "创建挂载点: $LOCAL_MOUNT_POINT"
mkdir -p "$LOCAL_MOUNT_POINT"

# 检查并删除现有目录
if [ "$(ls -A "$LOCAL_MOUNT_POINT" 2>/dev/null)" ]; then
    log_warn "目录中存在文件"
    rm -rf "$LOCAL_MOUNT_POINT"
    mkdir -p "$LOCAL_MOUNT_POINT"
fi

# 配置 fstab
log_info "配置自动挂载..."
if ! grep -q "$LOCAL_MOUNT_POINT" /etc/fstab 2>/dev/null; then
    echo "$NFS_SERVER:$NFS_SERVER_DIR $LOCAL_MOUNT_POINT nfs defaults,_netdev 0 0" >> /etc/fstab
    log_info "fstab 配置完成"
else
    log_warn "fstab 已配置"
fi

# 执行挂载
log_info "执行挂载..."
mount -t nfs "$NFS_SERVER:$NFS_SERVER_DIR" "$LOCAL_MOUNT_POINT"

# 验证
log_info "挂载状态:"
df -h | grep "$LOCAL_MOUNT_POINT" || log_warn "未检测到挂载"

log_info "=== 配置完成 ==="
