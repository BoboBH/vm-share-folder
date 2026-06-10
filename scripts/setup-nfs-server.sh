#!/bin/bash
# =============================================================================
# NFS 服务器配置脚本
# 用途: 在 vm01 上安装并配置 NFS 服务器
# 执行: sudo bash setup-nfs-server.sh
# =============================================================================

set -e  # 遇到错误立即退出

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 检查是否为 root 用户
check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "此脚本需要 root 权限，请使用 sudo 执行"
        exit 1
    fi
}

# 检测系统类型
detect_os() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
        VERSION=$VERSION_ID
    else
        log_error "无法检测操作系统类型"
        exit 1
    fi
    log_info "检测到操作系统: $OS $VERSION"
}

# 安装 NFS 服务器
install_nfs_server() {
    log_info "开始安装 NFS 服务器..."

    case "$OS" in
        ubuntu|debian)
            # 禁用代理并更新
            apt-get -o Acquire::http::Proxy=false -o Acquire::https::Proxy=false update
            apt-get -o Acquire::http::Proxy=false -o Acquire::https::Proxy=false install -y nfs-kernel-server
            ;;
        centos|rhel|rocky|almalinux)
            if command -v dnf &> /dev/null; then
                dnf install -y nfs-utils
            else
                yum install -y nfs-utils
            fi
            systemctl enable rpcbind
            systemctl start rpcbind
            ;;
        *)
            log_error "不支持的操作系统: $OS"
            exit 1
            ;;
    esac

    log_info "NFS 服务器安装完成"
}

# 创建共享目录
create_shared_dir() {
    local SHARE_DIR="/data/nfs"

    log_info "创建共享目录: $SHARE_DIR"

    mkdir -p "$SHARE_DIR"

    # 设置权限
    chown nobody:nogroup "$SHARE_DIR" 2>/dev/null || chown nfsnobody:nfsnobody "$SHARE_DIR"
    chmod 777 "$SHARE_DIR"

    log_info "共享目录创建完成，权限已设置"
}

# 配置 NFS 导出
configure_exports() {
    local SHARE_DIR="/data/nfs"
    local EXPORTS_FILE="/etc/exports"
    local EXPORT_LINE="$SHARE_DIR 192.168.0.0/24(rw,sync,no_subtree_check,no_root_squash)"

    log_info "配置 NFS 导出..."

    # 检查是否已配置
    if grep -q "$SHARE_DIR" "$EXPORTS_FILE" 2>/dev/null; then
        log_warn "NFS 导出配置已存在，跳过"
        return
    fi

    # 添加配置
    echo "$EXPORT_LINE" >> "$EXPORTS_FILE"

    log_info "NFS 导出配置完成"
}

# 启动 NFS 服务
start_nfs_service() {
    log_info "启动 NFS 服务..."

    case "$OS" in
        ubuntu|debian)
            systemctl enable nfs-kernel-server
            systemctl restart nfs-kernel-server
            ;;
        centos|rhel|rocky|almalinux)
            systemctl enable nfs-server
            systemctl start nfs-server
            ;;
    esac

    # 应用导出配置
    exportfs -ra

    log_info "NFS 服务已启动"
}

# 显示当前导出
show_exports() {
    log_info "当前 NFS 导出配置:"
    exportfs -v
}

# 主函数
main() {
    log_info "=== NFS 服务器配置开始 ==="

    check_root
    detect_os
    install_nfs_server
    create_shared_dir
    configure_exports
    start_nfs_service
    show_exports

    log_info "=== NFS 服务器配置完成 ==="
    log_info "服务器 IP: $(hostname -I | awk '{print $1}')"
    log_info "共享目录: /data/nfs"
    log_info "客户端可使用以下命令挂载:"
    log_info "  sudo mount -t nfs $(hostname -I | awk '{print $1}'):/data/nfs /data/share"
}

main "$@"
