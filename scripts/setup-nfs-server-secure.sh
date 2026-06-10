#!/bin/bash
# =============================================================================
# NFS 服务器配置脚本 (安全版)
# 使用特定用户和 idmapd 进行用户权限映射
# 执行: sudo bash setup-nfs-server-secure.sh
# =============================================================================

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

# 配置变量
NFS_USER="${NFS_USER:-nfsuser}"          # NFS 共享用户
NFS_GROUP="${NFS_GROUP:-nfsgroup}"      # NFS 共享组
SHARE_DIR="/data/nfs"
EXPORT_NETWORK="192.168.0.0/24"         # 允许的网段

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

# 创建 NFS 用户和组
create_nfs_user() {
    log_info "创建 NFS 专用用户和组..."

    # 检查组是否存在
    if ! getent group "$NFS_GROUP" &>/dev/null; then
        groupadd -r "$NFS_GROUP"
        log_info "已创建组: $NFS_GROUP"
    else
        log_warn "组 $NFS_GROUP 已存在"
    fi

    # 检查用户是否存在
    if ! id "$NFS_USER" &>/dev/null; then
        useradd -r -g "$NFS_GROUP" -s /sbin/nologin -d "$SHARE_DIR" "$NFS_USER"
        log_info "已创建用户: $NFS_USER"
    else
        log_warn "用户 $NFS_USER 已存在"
    fi
}

# 创建共享目录
create_shared_dir() {
    log_info "创建共享目录: $SHARE_DIR"

    mkdir -p "$SHARE_DIR"

    # 设置权限为 nfsuser:nfsgroup
    chown "$NFS_USER:$NFS_GROUP" "$SHARE_DIR"
    chmod 775 "$SHARE_DIR"

    log_info "共享目录权限已设置: $NFS_USER:$NFS_GROUP 775"
    log_warn "注意: 客户端需要有相同 UID/GID 的用户才能正确映射权限"
}

# 配置 idmapd (用户名映射)
configure_idmapd() {
    log_info "配置 idmapd..."

    local IDMAP_CONF="/etc/idmapd.conf"

    # 配置 idmapd
    cat > "$IDMAP_CONF" << 'EOF'
[General]
Verbosity = 0
# 本地域名称
Domain = localdomain

[Mapping]
# Nobody-User 和 Nobody-Group 用于无法映射的用户
Nobody-User = nobody
Nobody-Group = nogroup
EOF

    log_info "idmapd 配置完成"
}

# 配置 NFS 导出
configure_exports() {
    local EXPORTS_FILE="/etc/exports"

    log_info "配置 NFS 导出..."

    # 删除旧配置
    sed -i "/$SHARE_DIR/d" "$EXPORTS_FILE" 2>/dev/null

    # 添加新配置 (使用更安全的选项)
    cat >> "$EXPORTS_FILE" << EOF
# NFS 共享目录 - 安全配置
$SHARE_DIR $EXPORT_NETWORK(rw,sync,no_subtree_check,anonuid=$(id -u $NFS_USER),anongid=$(id -g $NFS_GROUP),sec=sys)
EOF

    log_info "NFS 导出配置完成"
    log_warn "配置说明:"
    log_warn "  - rw: 读写权限"
    log_warn "  - sync: 同步写入"
    log_warn "  - no_subtree_check: 禁用子树检查"
    log_warn "  - anonuid/anongid: 匿名用户映射到 $NFS_USER:$NFS_GROUP"
    log_warn "  - sec=sys: 使用系统认证"
}

# 启动 NFS 服务
start_nfs_service() {
    log_info "启动 NFS 服务..."

    # 重启 idmapd
    systemctl restart nfs-idmapd 2>/dev/null || true

    case "$OS" in
        ubuntu|debian)
            systemctl enable nfs-kernel-server
            systemctl restart nfs-kernel-server
            ;;
        centos|rhel|rocky|almalinux)
            systemctl enable nfs-server
            systemctl restart nfs-server
            ;;
    esac

    # 应用导出配置
    exportfs -ra

    log_info "NFS 服务已启动"
}

# 显示配置信息
show_config() {
    log_info "=== 当前 NFS 配置 ==="
    log_info "共享目录: $SHARE_DIR"
    log_info "所有者: $(stat -c '%U:%G' $SHARE_DIR)"
    log_info "权限: $(stat -c '%a' $SHARE_DIR)"
    log_info "$NFS_USER UID: $(id -u $NFS_USER)"
    log_info "$NFS_GROUP GID: $(id -g $NFS_GROUP)"

    log_info ""
    log_info "=== NFS 导出配置 ==="
    exportfs -v
}

# 显示客户端说明
show_client_instructions() {
    log_info ""
    log_info "=== 客户端配置说明 ==="
    log_info ""
    log_info "在客户端 vm01/vm02 上执行以下操作:"
    log_info ""
    log_info "1. 创建相同的用户和组:"
    log_info "   sudo groupadd -g $(id -g $NFS_GROUP) $NFS_GROUP"
    log_info "   sudo useradd -u $(id -u $NFS_USER) -g $NFS_GROUP $NFS_USER"
    log_info ""
    log_info "2. 或者确保普通用户 UID/GID 匹配后，正常挂载即可"
    log_info "   sudo mount -t nfs $(hostname -I | awk '{print $1}'):$SHARE_DIR /data/share"
    log_info ""
    log_warn "注意: 如果客户端没有相同 UID/GID 的用户，"
    log_warn "      文件将显示为 anonuid/anongid 指定的用户"
}

# 主函数
main() {
    log_info "=== NFS 服务器安全配置开始 ==="

    check_root
    detect_os
    install_nfs_server
    create_nfs_user
    create_shared_dir
    configure_idmapd
    configure_exports
    start_nfs_service
    show_config
    show_client_instructions

    log_info ""
    log_info "=== NFS 服务器配置完成 ==="
}

main "$@"
