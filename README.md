# NFS 共享目录配置

在两台虚拟机之间配置 NFS 共享存储，实现文件共享和数据同步。

## 环境信息

| 主机 | IP | 别名 | 角色 | 用户 | 密码 |
|------|-----|------|------|------|------|
| 虚拟机1 | 192.168.0.122 | vm01 | NFS 服务器 + 客户端 | bobo | 791013 |
| 虚拟机2 | 192.168.0.123 | vm02 | NFS 客户端 | bobo | 123456 |

**共享配置**:
- NFS 服务器共享目录: `/data/nfs`
- 客户端挂载目录: `/data/share`

## 快速开始

### 步骤 1: 配置 vm01 (NFS 服务器)

登录 vm01 并执行:

```bash
# 登录 vm01
ssh bobo@192.168.0.122

# 上传并执行服务器配置脚本
sudo bash setup-nfs-server.sh
```

### 步骤 2: 配置 vm01 和 vm02 (NFS 客户端)

在两台虚拟机上分别执行:

**vm01:**
```bash
sudo bash setup-nfs-client.sh
```

**vm02:**
```bash
# 登录 vm02
ssh bobo@192.168.0.123

# 上传并执行客户端配置脚本
sudo bash setup-nfs-client.sh
```

### 步骤 3: 验证配置

在每台虚拟机上执行验证脚本:

```bash
sudo bash verify.sh
```

## 脚本说明

### setup-nfs-server.sh

NFS 服务器配置脚本，仅在 **vm01** 上执行。

**功能**:
- 安装 `nfs-kernel-server` (Ubuntu/Debian) 或 `nfs-utils` (CentOS/RHEL)
- 创建共享目录 `/data/nfs`
- 配置 NFS 导出 (`/etc/exports`)
- 启动并启用 NFS 服务

**执行**:
```bash
sudo bash setup-nfs-server.sh
```

### setup-nfs-client.sh

NFS 客户端配置脚本，在 **vm01 和 vm02** 上执行。

**功能**:
- 安装 `nfs-common` (Ubuntu/Debian) 或 `nfs-utils` (CentOS/RHEL)
- 检查 `/data/share` 是否存在，如有文件会提示用户确认删除
- 创建挂载点 `/data/share`
- 配置自动挂载 (`/etc/fstab`)
- 执行挂载操作

**注意**: 如果 `/data/share` 目录已存在且包含文件，脚本会列出文件并要求用户输入 `yes` 确认删除。输入其他任意键将退出脚本。

**执行**:
```bash
sudo bash setup-nfs-client.sh
```

**自定义 NFS 服务器地址**:
```bash
sudo NFS_SERVER=192.168.0.122 bash setup-nfs-client.sh
```

### verify.sh

验证脚本，检查 NFS 配置是否正常工作。

**检查项**:
- NFS 服务运行状态
- 共享目录/挂载点是否存在
- NFS 是否正确导出
- 客户端是否正确挂载
- 读写权限是否正常
- 跨主机文件同步

**执行**:
```bash
sudo bash verify.sh
```

## 目录结构

```
vm-share-folder/
├── README.md                           # 快速开始指南
├── MANUAL.md                           # 生产环境部署手册 ⭐ (详细步骤)
├── scripts/
│   ├── setup-nfs-server.sh             # NFS 服务器配置脚本 (基础版)
│   ├── setup-nfs-client.sh             # NFS 客户端配置脚本 (基础版)
│   ├── setup-nfs-server-secure.sh      # NFS 服务器配置脚本 (安全版) ⭐
│   ├── setup-nfs-client-secure.sh      # NFS 客户端配置脚本 (安全版) ⭐
│   ├── verify.sh                       # 验证脚本
│   ├── transfer-nfs-binaries.py        # 二进制文件传输工具
│   └── install-nfs-vm02.sh             # vm02 手动安装脚本
└── memory/
    └── vm-credentials.md              # 虚拟机凭据记忆
```

## 手动操作参考

### vm01 - NFS 服务器配置

```bash
# 安装 NFS 服务器
sudo apt update
sudo apt install -y nfs-kernel-server

# 创建共享目录
sudo mkdir -p /data/nfs
sudo chown nobody:nogroup /data/nfs
sudo chmod 777 /data/nfs

# 配置 NFS 导出
echo "/data/nfs 192.168.0.0/24(rw,sync,no_subtree_check,no_root_squash)" | sudo tee -a /etc/exports

# 启动服务
sudo exportfs -ra
sudo systemctl enable nfs-kernel-server
sudo systemctl restart nfs-kernel-server

# 验证导出
sudo exportfs -v
```

### vm01/vm02 - NFS 客户端配置

```bash
# 安装 NFS 客户端
sudo apt update
sudo apt install -y nfs-common

# 创建挂载点
sudo mkdir -p /data/share

# 配置自动挂载
echo "192.168.0.122:/data/nfs /data/share nfs defaults,_netdev 0 0" | sudo tee -a /etc/fstab

# 执行挂载
sudo mount -a

# 验证挂载
df -h | grep /data/share
```

## 故障排查

### 问题: 无法挂载 NFS

**症状**:
```
mount.nfs: Connection timed out
```

**解决方案**:
1. 检查网络连通性: `ping 192.168.0.122`
2. 检查 NFS 服务是否运行: `sudo systemctl status nfs-kernel-server`
3. 检查防火墙规则

### 问题: 权限不足

**症状**:
```
Permission denied
```

**解决方案**:
1. 检查服务器 `/etc/exports` 配置中是否有 `no_root_squash`
2. 重新加载配置: `sudo exportfs -ra`
3. 重新挂载: `sudo umount /data/share && sudo mount -a`

### 问题: 重启后挂载丢失

**检查**:
```bash
# 检查 fstab 配置
cat /etc/fstab | grep /data/share
```

**解决方案**: 确保 `_netdev` 选项已添加，表示网络设备需要在网络可用后再挂载。

### 问题: CentOS/RHEL 系统

在 CentOS/RHEL 系统上，NFS 服务名为 `nfs-server` 而非 `nfs-kernel-server`:

```bash
# CentOS/RHEL 启动 NFS
sudo systemctl enable nfs-server
sudo systemctl start nfs-server
```

## 防火墙配置

如果虚拟机启用了防火墙，需要开放以下端口:

```bash
# Ubuntu/Debian (ufw)
sudo ufw allow from 192.168.0.0/24 to any port nfs
sudo ufw allow from 192.168.0.0/24 to any port 111

# CentOS/RHEL (firewalld)
sudo firewall-cmd --permanent --add-service=nfs
sudo firewall-cmd --permanent --add-service=rpc-bind
sudo firewall-cmd --reload
```

## 安全配置 (推荐)

### 问题说明

默认配置使用 `nobody:nogroup` 作为共享目录所有者，存在以下安全隐患：
- 任何用户都可以读写共享目录
- 无用户级别鉴权
- 所有写入的文件都属于 nobody，无法追踪创建者

### 安全方案

本方案提供 **setup-nfs-server-secure.sh** 和 **setup-nfs-client-secure.sh** 脚本，实现：

| 功能 | 说明 |
|------|------|
| **专用用户** | 创建 `nfsuser:nfsgroup` 作为共享目录所有者 |
| **用户映射** | 配置 idmapd 实现客户端用户权限正确映射 |
| **安全选项** | 使用 `anonuid/anongid` 替代 `no_root_squash` |

### 步骤 1: 配置 vm01 (安全版)

```bash
# 执行安全版服务器配置
sudo bash setup-nfs-server-secure.sh
```

**输出信息**:
```
已创建用户: nfsuser (UID: 65534)
已创建组: nfsgroup (GID: 65534)
共享目录权限已设置: nfsuser:nfsgroup 775

客户端配置说明:
1. 创建相同的用户和组:
   sudo groupadd -g 65534 nfsgroup
   sudo useradd -u 65534 -g nfsgroup nfsuser
```

### 步骤 2: 配置 vm01/vm02 (安全版)

```bash
sudo bash setup-nfs-client-secure.sh
```

脚本会自动创建 `nfsuser:nfsgroup` 用户，确保与服务器权限一致。

### 权限映射原理

1. **服务器端**: `/data/nfs` 归 `nfsuser:nfsgroup` 所有
2. **客户端**:
   - 如果存在相同 UID/GID 的用户 → 正常权限
   - 如果不存在 → 映射到 `nfsuser:nfsgroup`

### /etc/exports 安全配置

```bash
# 安全版配置
/data/nfs 192.168.0.0/24(rw,sync,no_subtree_check,anonuid=65534,anongid=65534,sec=sys)

# vs 默认配置
/data/nfs 192.168.0.0/24(rw,sync,no_subtree_check,no_root_squash)
```

**选项说明**:
- `anonuid=65534`: 匿名用户映射到 UID 65534 (nfsuser)
- `anongid=65534`: 匿名组映射到 GID 65534 (nfsgroup)
- `sec=sys`: 使用系统认证 (可升级为 Kerberos)

## 安全建议

1. **网络隔离**: 在生产环境中，建议将 NFS 放在内网，不对外暴露
2. **限制访问范围**: `/etc/exports` 中使用最小必要的网段
3. **使用只读**: 如果客户端只需要读取，使用 `ro` 代替 `rw`
4. **定期备份**: 对共享的重要数据进行定期备份
5. **使用安全版脚本**: 建议使用 `*-secure.sh` 脚本而非默认版本

## 生产环境部署

将本项目克隆到生产环境:

```bash
# 克隆项目
git clone <repository-url> vm-share-folder
cd vm-share-folder

# 按照快速开始步骤执行
```

或者在每台服务器上单独上传并执行相应的脚本。

## 许可

本配置脚本可自由用于生产环境。
