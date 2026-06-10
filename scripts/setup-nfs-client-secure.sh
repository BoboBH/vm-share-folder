#!/bin/bash
# =============================================================================
# NFS 客户端配置脚本 (安全版)
# 支持用户权限映射
# 执行: sudo bash setup-nfs-client-secure.sh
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
NFS_SERVER="${NFS_SERVER:-192.168.0.122}"
NFS_SERVER_DIR="/data/nfs"
LOCAL_MOUNT_POINT="/data/share"

# 服务器上的用户配置 (需要与服务器一致)
NFS_USER="${NFS_USER:-nfsuser}"
NFS_GROUP="${NFS_GROUP:-nfsgroup}"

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

# 检查网络连通性
check_network() {
    log_info "检查 NFS 服务器连通性: $NFS_SERVER"

    if ping -c 1 -W 2 "$NFS_SERVER" &> /dev/null; then
        log_info "NFS 服务器网络可达"
    else
        log_error "无法连接到 NFS 服务器: $NFS_SERVER"
        exit 1
    fi
}

# 安装 NFS 客户端
install_nfs_client() {
    log_info "开始安装 NFS 客户端..."

    case "$OS" in
        ubuntu|debian)
            apt-get -o Acquire::http::Proxy=false -o Acquire::https::Proxy=false update
            apt-get -o Acquire::http::Proxy=false -o Acquire::https::Proxy=false install -y nfs-common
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

    log_info "NFS 客户端安装完成"
}

# 创建本地用户 (与服务器对应)
create_local_user() {
    log_info "检查本地用户配置..."

    # 检查是否需要创建用户
    if ! id "$NFS_USER" &>/dev/null; then
        log_warn "本地用户 $NFS_USER 不存在"
        log_info "将创建本地用户以匹配服务器权限..."

        # 检查组是否存在
        if ! getent group "$NFS_GROUP" &>/dev/null; then
            log_info "创建组: $NFS_GROUP"
            groupadd -g 65534 "$NFS_GROUP" 2>/dev/null || groupadd -r "$NFS_GROUP"
        fi

        # 创建用户 (UID 应该与服务器一致)
        log_info "创建用户: $NFS_USER"
        useradd -u 65534 -g "$NFS_GROUP" -s /sbin/nologin -d /data/nfs "$NFS_USER" 2>/dev/null || \
        useradd -r -g "$NFS_GROUP" "$NFS_USER"

        log_info "本地用户已创建: $NFS_USER (UID: $(id -u $NFS_USER), GID: $(id -g $NFS_USER))"
    else
        log_info "本地用户 $NFS_USER 已存在 (UID: $(id -u $NFS_USER), GID: $(id -g $NFS_USER))"
    fi
}

# 配置 idmapd
configure_idmapd() {
    log_info "配置 idmapd..."

    local IDMAP_CONF="/etc/idmapd.conf"

    cat > "$IDMAP_CONF" << 'EOF'
[General]
Verbosity = 0
Domain = localdomain

[Mapping]
Nobody-User = nobody
Nobody-Group = nogroup
EOF

    # 重启 idmapd
    systemctl restart nfs-idmapd 2>/dev/null || true

    log_info "idmapd 配置完成"
}

# 创建挂载点
create_mount_point() {
    log_info "检查挂载点: $LOCAL_MOUNT_POINT"

    if [ -e "$LOCAL_MOUNT_POINT" ]; then
        log_warn "检测到 $LOCAL_MOUNT_POINT 已存在"

        if mount | grep -q "$LOCAL_MOUNT_POINT"; then
            log_info "检测到已挂载，先卸载..."
            umount "$LOCAL_MOUNT_POINT" 2>/dev/null || true
        fi

        if [ -d "$LOCAL_MOUNT_POINT" ] && [ "$(ls -A "$LOCAL_MOUNT_POINT" 2>/dev/null)" ]; then
            log_error "目录中存在文件："
            ls -la "$LOCAL_MOUNT_POINT"

            echo -e "${YELLOW}================================================${NC}"
            echo -e "${YELLOW}警告: 删除 $LOCAL_MOUNT_POINT 将丢失所有数据！${NC}"
            echo -e "${YELLOW}================================================${NC}"
            echo -n "是否删除目录并继续？(输入 'yes' 确认): "

            read -r RESPONSE

            if [ "$RESPONSE" != "yes" ]; then
                log_error "用户取消操作，脚本退出"
                exit 1
            fi

            log_info "用户确认删除，正在删除目录..."
            rm -rf "$LOCAL_MOUNT_POINT"
        else
            rm -rf "$LOCAL_MOUNT_POINT"
        fi
    fi

    mkdir -p "$LOCAL_MOUNT_POINT"
    log_info "挂载点创建完成"
}

# 配置自动挂载
configure_fstab() {
    local FSTAB_FILE="/etc/fstab"
    local FSTAB_LINE="$NFS_SERVER:$NFS_SERVER_DIR $LOCAL_MOUNT_POINT nfs defaults,_netdev 0 0"

    log_info "配置自动挂载..."

    if grep -q "$LOCAL_MOUNT_POINT" "$FSTAB_FILE" 2>/dev/null; then
        log_warn "fstab 中已存在挂载配置，跳过"
        return
    fi

    echo "$FSTAB_LINE" >> "$FSTAB_FILE"

    log_info "自动挂载配置完成"
}

# 执行挂载
do_mount() {
    log_info "执行挂载..."

    if mount | grep -q "$LOCAL_MOUNT_POINT"; then
        log_warn "检测到已挂载，先卸载..."
        umount "$LOCAL_MOUNT_POINT" 2>/dev/null || true
    fi

    mount -t nfs "$NFS_SERVER:$NFS_SERVER_DIR" "$LOCAL_MOUNT_POINT"

    log_info "挂载完成"
}

# 显示挂载状态
show_mount_status() {
    log_info "当前挂载状态:"
    df -h | grep "$LOCAL_MOUNT_POINT" || log_warn "未检测到挂载"
}

# 测试读写权限
test_permissions() {
    log_info "测试读写权限..."

    # 测试写入
    echo "Test from $(hostname) at $(date)" > "$LOCAL_MOUNT_POINT/.test_write_$$" 2>/dev/null

    if [ $? -eq 0 ]; then
        log_info "✓ 写入测试成功"

        # 测试读取
        if cat "$LOCAL_MOUNT_POINT/.test_write_$$" > /dev/null 2>&1; then
            log_info "✓ 读取测试成功"
            rm -f "$LOCAL_MOUNT_POINT/.test_write_$$"
        else
            log_warn "✗ 读取测试失败"
        fi
    else
        log_warn "✗ 写入测试失败 (可能需要调整权限)"
    fi
}

# 主函数
main() {
    log_info "=== NFS 客户端配置开始 ==="
    log_info "NFS 服务器: $NFS_SERVER"
    log_info "远程目录: $NFS_SERVER_DIR"
    log_info "本地挂载点: $LOCAL_MOUNT_POINT"

    check_root
    detect_os
    check_network
    install_nfs_client
    create_local_user
    configure_idmapd
    create_mount_point
    configure_fstab
    do_mount
    show_mount_status
    test_permissions

    log_info "=== NFS 客户端配置完成 ==="
    log_info "重启后将自动挂载 $LOCAL_MOUNT_POINT"
}

main "$@"
