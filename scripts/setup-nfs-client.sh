#!/bin/bash
# =============================================================================
# NFS 客户端配置脚本
# 用途: 在 vm01/vm02 上安装 NFS 客户端并挂载共享目录
# 执行: sudo bash setup-nfs-client.sh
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

# NFS 服务器配置 (可修改)
NFS_SERVER="${NFS_SERVER:-192.168.0.122}"
NFS_SERVER_DIR="/data/nfs"
LOCAL_MOUNT_POINT="/data/share"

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
            # 禁用代理并更新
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

# 创建挂载点
create_mount_point() {
    log_info "检查挂载点: $LOCAL_MOUNT_POINT"

    # 检查目录是否已存在
    if [ -e "$LOCAL_MOUNT_POINT" ]; then
        log_warn "检测到 $LOCAL_MOUNT_POINT 已存在"

        # 检查是否为挂载点
        if mount | grep -q "$LOCAL_MOUNT_POINT"; then
            log_info "检测到已挂载，先卸载..."
            umount "$LOCAL_MOUNT_POINT" 2>/dev/null || true
        fi

        # 检查目录中是否有文件
        if [ -d "$LOCAL_MOUNT_POINT" ] && [ "$(ls -A "$LOCAL_MOUNT_POINT" 2>/dev/null)" ]; then
            log_error "目录中存在文件："
            ls -la "$LOCAL_MOUNT_POINT"

            echo -e "${YELLOW}================================================${NC}"
            echo -e "${YELLOW}警告: 删除 $LOCAL_MOUNT_POINT 将丢失所有数据！${NC}"
            echo -e "${YELLOW}================================================${NC}"
            echo -n "是否删除目录并继续？(输入 'yes' 确认，其他任意键退出): "

            read -r RESPONSE

            if [ "$RESPONSE" != "yes" ]; then
                log_error "用户取消操作，脚本退出"
                exit 1
            fi

            log_info "用户确认删除，正在删除目录..."
            rm -rf "$LOCAL_MOUNT_POINT"
        else
            # 空目录或文件，直接删除
            log_info "删除现有的 $LOCAL_MOUNT_POINT"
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

    # 检查是否已配置
    if grep -q "$LOCAL_MOUNT_POINT" "$FSTAB_FILE" 2>/dev/null; then
        log_warn "fstab 中已存在挂载配置，跳过"
        return
    fi

    # 添加配置
    echo "$FSTAB_LINE" >> "$FSTAB_FILE"

    log_info "自动挂载配置完成"
}

# 执行挂载
do_mount() {
    log_info "执行挂载..."

    # 先尝试卸载（如果已挂载）
    if mount | grep -q "$LOCAL_MOUNT_POINT"; then
        log_warn "检测到已挂载，先卸载..."
        umount "$LOCAL_MOUNT_POINT" 2>/dev/null || true
    fi

    # 挂载
    mount -t nfs "$NFS_SERVER:$NFS_SERVER_DIR" "$LOCAL_MOUNT_POINT"

    log_info "挂载完成"
}

# 显示挂载状态
show_mount_status() {
    log_info "当前挂载状态:"
    df -h | grep "$LOCAL_MOUNT_POINT" || log_warn "未检测到挂载"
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
    create_mount_point
    configure_fstab
    do_mount
    show_mount_status

    log_info "=== NFS 客户端配置完成 ==="
    log_info "重启后将自动挂载 $LOCAL_MOUNT_POINT"
}

main "$@"
