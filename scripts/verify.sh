#!/bin/bash
# =============================================================================
# NFS 验证脚本
# 用途: 验证 NFS 服务器和客户端配置是否正常工作
# 执行: sudo bash verify.sh
#
# 此脚本需要在以下环境执行:
#   - vm01: 验证 NFS 服务器配置
#   - vm01/vm02: 验证 NFS 客户端挂载和读写权限
# =============================================================================

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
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

log_section() {
    echo -e "${BLUE}=== $1 ===${NC}"
}

# 获取主机名和 IP
get_host_info() {
    HOSTNAME=$(hostname)
    IP=$(hostname -I | awk '{print $1}')
    log_info "当前主机: $HOSTNAME ($IP)"
}

# 检查是否为 NFS 服务器
is_nfs_server() {
    if systemctl list-units --type=service | grep -q "nfs-server\|nfs-kernel-server"; then
        return 0
    fi
    if command -v exportfs &> /dev/null && exportfs -v &> /dev/null; then
        return 0
    fi
    return 1
}

# 验证 NFS 服务器
verify_nfs_server() {
    log_section "验证 NFS 服务器"

    local SHARE_DIR="/data/nfs"

    # 检查共享目录
    if [ -d "$SHARE_DIR" ]; then
        log_info "✓ 共享目录存在: $SHARE_DIR"
    else
        log_error "✗ 共享目录不存在: $SHARE_DIR"
        return 1
    fi

    # 检查 NFS 服务状态
    if systemctl is-active --quiet nfs-server 2>/dev/null || \
       systemctl is-active --quiet nfs-kernel-server 2>/dev/null; then
        log_info "✓ NFS 服务运行中"
    else
        log_error "✗ NFS 服务未运行"
        return 1
    fi

    # 检查导出配置
    if exportfs -v 2>/dev/null | grep -q "$SHARE_DIR"; then
        log_info "✓ NFS 导出配置正确"
        exportfs -v
    else
        log_error "✗ NFS 导出配置不正确"
        return 1
    fi

    # 检查网络监听
    if ss -tuln | grep -q ":2049 "; then
        log_info "✓ NFS 端口 (2049) 监听中"
    else
        log_warn "✗ NFS 端口 (2049) 未监听"
    fi

    log_info "NFS 服务器验证通过"
    return 0
}

# 验证 NFS 客户端挂载
verify_nfs_client() {
    log_section "验证 NFS 客户端挂载"

    local MOUNT_POINT="/data/share"

    # 检查挂载点
    if [ -d "$MOUNT_POINT" ]; then
        log_info "✓ 挂载点目录存在: $MOUNT_POINT"
    else
        log_error "✗ 挂载点目录不存在: $MOUNT_POINT"
        return 1
    fi

    # 检查是否已挂载
    if mount | grep -q "$MOUNT_POINT"; then
        log_info "✓ NFS 已挂载到 $MOUNT_POINT"

        # 显示挂载详情
        mount | grep "$MOUNT_POINT"
        df -h | grep "$MOUNT_POINT"
    else
        log_error "✗ NFS 未挂载到 $MOUNT_POINT"
        return 1
    fi

    # 检查 fstab 配置
    if grep -q "$MOUNT_POINT" /etc/fstab 2>/dev/null; then
        log_info "✓ fstab 自动挂载配置存在"
        grep "$MOUNT_POINT" /etc/fstab
    else
        log_warn "✗ fstab 中未配置自动挂载，重启后需要手动挂载"
    fi

    log_info "NFS 客户端挂载验证通过"
    return 0
}

# 验证读写权限
verify_read_write() {
    log_section "验证读写权限"

    local MOUNT_POINT="/data/share"
    local TEST_FILE="$MOUNT_POINT/.nfs_test_$(date +%s)"
    local TEST_CONTENT="Test from $(hostname) at $(date)"

    # 测试写入
    if echo "$TEST_CONTENT" > "$TEST_FILE" 2>/dev/null; then
        log_info "✓ 写入测试成功"

        # 测试读取
        if cat "$TEST_FILE" | grep -q "$TEST_CONTENT"; then
            log_info "✓ 读取测试成功"
        else
            log_error "✗ 读取测试失败"
            return 1
        fi

        # 清理测试文件
        rm -f "$TEST_FILE"
        log_info "✓ 测试文件已清理"
    else
        log_error "✗ 写入测试失败，可能没有写权限"
        return 1
    fi

    # 列出目录内容
    log_info "当前共享目录内容:"
    ls -la "$MOUNT_POINT" || log_warn "无法列出目录内容"

    log_info "读写权限验证通过"
    return 0
}

# 测试跨主机同步 (可选)
verify_cross_host_sync() {
    log_section "测试跨主机文件同步"

    local MOUNT_POINT="/data/share"
    local SYNC_FILE="$MOUNT_POINT/.sync_test_$(hostname)_$(date +%s)"

    # 创建同步测试文件
    echo "Sync test from $(hostname) at $(date)" > "$SYNC_FILE"
    log_info "已创建同步测试文件: $(basename $SYNC_FILE)"

    log_info "请在其他主机上检查是否能看到此文件"
    ls -la "$MOUNT_POINT"/.sync_* 2>/dev/null || true
}

# 主函数
main() {
    log_section "NFS 配置验证"
    get_host_info

    # 检查是服务器还是客户端
    if is_nfs_server; then
        verify_nfs_server || exit 1
    fi

    verify_nfs_client || exit 1
    verify_read_write || exit 1
    verify_cross_host_sync

    log_section "验证完成 - 所有检查通过!"
}

main "$@"
