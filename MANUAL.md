# NFS 共享目录生产环境部署手册

## 📋 部署信息确认

**⚠️ 重要：在开始之前，请确认以下信息并替换为本环境的实际值**

| 配置项 | 示例值 | **您的生产环境值** | 说明 |
|--------|--------|---------------------|------|
| NFS 服务器 IP | 192.168.0.122 | `__________` | ⚠️ **重点替换** |
| NFS 服务器别名 | vm01 | `__________` | 可选，方便识别 |
| 客户端 IP 1 | 192.168.0.122 | `__________` | ⚠️ **重点替换** |
| 客户端 IP 2 | 192.168.0.123 | `__________` | ⚠️ **重点替换** |
| 允许的网段 | 192.168.0.0/24 | `__________` | ⚠️ **根据实际情况修改** |
| 共享目录 | /data/nfs | (固定) | 服务器共享目录 |
| 挂载目录 | /data/share | (固定) | 客户端挂载目录 |
| NFS 用户 | nfsuser | (固定) | 专用用户名 |
| NFS 组 | nfsgroup | (固定) | 专用组名 |

---

## 📦 第一部分：NFS 服务器配置 (生产服务器)

**⚠️ 在以下服务器上执行：**
- **服务器 IP**: `__________` (请填写您的生产服务器 IP)
- **登录用户**: `__________`
- **操作系统**: Ubuntu/Debian 或 CentOS/RHEL

### 步骤 1: 登录服务器

```bash
ssh <用户名>@<服务器IP>
# 例如: ssh admin@192.168.1.100
```

### 步骤 2: 检查系统信息

```bash
# 查看系统版本
cat /etc/os-release | grep -E "NAME|VERSION"

# 查看当前用户
whoami

# 检查是否有 root 权限
sudo -v
```

### 步骤 3: 安装 NFS 服务器软件

**Ubuntu/Debian 系统**:
```bash
# ⚠️ 注意：如果配置了代理，临时禁用
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

# 更新软件包列表
sudo apt update

# 安装 NFS 服务器
sudo apt install -y nfs-kernel-server rpcbind

# 验证安装
dpkg -l | grep nfs
```

**CentOS/RHEL 系统**:
```bash
# 安装 NFS 工具
sudo dnf install -y nfs-utils rpcbind  # CentOS 8/RHEL 8+
# 或
sudo yum install -y nfs-utils rpcbind  # CentOS 7/RHEL 7

# 启动 rpcbind
sudo systemctl enable rpcbind
sudo systemctl start rpcbind
```

### 步骤 4: 创建专用用户和组

```bash
# ⚠️ 固定使用 UID/GID 65534，确保所有服务器一致
sudo groupadd -g 65534 nfsgroup
sudo useradd -u 65534 -g nfsgroup -s /sbin/nologin -d /data/nfs nfsuser

# 验证用户创建
id nfsuser
# 预期输出: uid=65534(nfsuser) gid=65534(nfsgroup) groups=65534(nfsgroup)
```

### 步骤 5: 创建共享目录

```bash
# 创建共享目录
sudo mkdir -p /data/nfs

# 设置所有者和权限
sudo chown nfsuser:nfsgroup /data/nfs
sudo chmod 775 /data/nfs

# 验证配置
ls -ld /data/nfs
# 预期输出: drwxrwxr-x 2 nfsuser nfsgroup 4096 ... /data/nfs
```

### 步骤 6: 配置 NFS 导出

```bash
# ⚠️ 重点：将 192.168.0.0/24 替换为您的实际网段
sudo tee -a /etc/exports << 'EOF'
# NFS 共享目录
/data/nfs 192.168.0.0/24(rw,sync,no_subtree_check,anonuid=65534,anongid=65534,sec=sys)
EOF

# 查看配置
cat /etc/exports
```

**配置说明**:
- `192.168.0.0/24` → ⚠️ **替换为您的实际网段**
- `rw` - 读写权限
- `sync` - 同步写入
- `no_subtree_check` - 禁用子树检查
- `anonuid=65534` - 匿名用户映射到 nfsuser
- `anongid=65534` - 匿名组映射到 nfsgroup
- `sec=sys` - 使用系统认证

### 步骤 7: 配置用户映射 (idmapd)

```bash
# 配置 idmapd
sudo tee /etc/idmapd.conf << 'EOF'
[General]
Verbosity = 0
Domain = localdomain

[Mapping]
Nobody-User = nobody
Nobody-Group = nogroup
EOF
```

### 步骤 8: 启动 NFS 服务

```bash
# 应用导出配置
sudo exportfs -ra

# 启动并启用服务
sudo systemctl enable nfs-kernel-server  # Ubuntu/Debian
# 或
sudo systemctl enable nfs-server        # CentOS/RHEL

sudo systemctl restart nfs-kernel-server # Ubuntu/Debian  
# 或
sudo systemctl restart nfs-server       # CentOS/RHEL

# 重启 idmapd
sudo systemctl restart nfs-idmapd 2>/dev/null || true
```

### 步骤 9: 验证配置

```bash
# 检查 NFS 服务状态
sudo systemctl status nfs-kernel-server  # Ubuntu/Debian
# 或
sudo systemctl status nfs-server        # CentOS/RHEL

# 查看导出列表
sudo exportfs -v

# 检查端口监听
sudo ss -tuln | grep -E '2049|111'
```

**预期输出**:
```
/data/nfs <您的网段>(sync,wdelay,hide,no_subtree_check,sec=sys,rw,secure,anonuid=65534,anongid=65534,...)
```

---

## 📦 第二部分：NFS 客户端配置

**⚠️ 在以下服务器上执行：**
- **服务器 IP**: `__________`, `__________` (请填写您的客户端服务器 IP)

### 步骤 1: 登录客户端服务器

```bash
ssh <用户名>@<客户端IP>
```

### 步骤 2: 安装 NFS 客户端软件

**Ubuntu/Debian 系统**:
```bash
# 禁用代理
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

# 更新并安装
sudo apt update
sudo apt install -y nfs-common
```

**CentOS/RHEL 系统**:
```bash
sudo dnf install -y nfs-utils  # CentOS 8/RHEL 8+
# 或
sudo yum install -y nfs-utils  # CentOS 7/RHEL 7
```

### 步骤 3: 创建本地用户 (与服务器一致)

```bash
# ⚠️ 重要：必须使用与服务器相同的 UID/GID
sudo groupadd -g 65534 nfsgroup 2>/dev/null || true
sudo useradd -u 65534 -g nfsgroup -s /sbin/nologin nfsuser 2>/dev/null || true

# 验证
id nfsuser 2>/dev/null || echo "用户已存在或创建失败"
```

### 步骤 4: 配置 idmapd

```bash
sudo tee /etc/idmapd.conf << 'EOF'
[General]
Verbosity = 0
Domain = localdomain

[Mapping]
Nobody-User = nobody
Nobody-Group = nogroup
EOF

sudo systemctl restart nfs-idmapd 2>/dev/null || true
```

### 步骤 5: 创建挂载点

```bash
# 创建挂载目录
sudo mkdir -p /data/share

# 检查是否有现有内容
ls -la /data/share
```

**⚠️ 如果目录已存在且有文件**:
```bash
# 查看现有文件
ls -la /data/share

# 如果需要删除旧内容（⚠️ 谨慎操作！）
sudo rm -rf /data/share/*
sudo umount /data/share 2>/dev/null || true
```

### 步骤 6: 配置自动挂载

```bash
# ⚠️ 重点：将 192.168.0.122 替换为您的 NFS 服务器 IP
sudo tee -a /etc/fstab << 'EOF'
# NFS 挂载 - 服务器 IP: 192.168.0.122
192.168.0.122:/data/nfs /data/share nfs defaults,_netdev 0 0
EOF
```

**配置说明**:
- `192.168.0.122` → ⚠️ **替换为您的 NFS 服务器 IP**
- `_netdev` - 等待网络可用后再挂载（重启自动挂载必需）

### 步骤 7: 执行挂载

```bash
# 执行挂载
sudo mount -a

# 验证挂载
df -h | grep /data/share
```

**预期输出**:
```
192.168.0.122:/data/nfs   118G   74G   39G  66% /data/share
```

### 步骤 8: 验证读写权限

```bash
# 测试写入
echo "测试文件 from $(hostname)" | sudo tee /data/share/test_$(hostname).txt

# 查看文件
ls -la /data/share/

# 测试读取
sudo cat /data/share/test_*.txt

# 清理测试文件
sudo rm -f /data/share/test_*.txt
```

---

## ✅ 第三部分：验证配置

### 在 NFS 服务器上执行

```bash
# 查看连接的客户端
sudo showmount -a

# 查看导出状态
sudo exportfs -v
```

### 在所有客户端上执行

```bash
# 检查挂载状态
df -h | grep /data/share

# 检查 fstab 配置
cat /etc/fstab | grep /data/share

# 检查 systemd 服务
systemctl is-enabled remote-fs.target
```

### 测试跨主机文件同步

```bash
# 在客户端 1 上创建测试文件
echo "来自客户端1" | sudo tee /data/share/from_client1.txt

# 在客户端 2 上查看
cat /data/share/from_client1.txt

# 清理
sudo rm -f /data/share/from_client1.txt
```

---

## 🔧 第四部分：防火墙配置

**⚠️ 如果服务器启用了防火墙，需要开放以下端口**

### Ubuntu/Debian (ufw)

```bash
# 开放 NFS 端口
sudo ufw allow from <您的网段> to any port nfs
sudo ufw allow from <您的网段> to any port 2049
sudo ufw allow from <您的网段> to any port 111

# 重新加载
sudo ufw reload

# 查看规则
sudo ufw status numbered
```

### CentOS/RHEL (firewalld)

```bash
# 添加 NFS 服务
sudo firewall-cmd --permanent --add-service=nfs
sudo firewall-cmd --permanent --add-service=rpc-bind
sudo firewall-cmd --permanent --add-service=mountd
sudo firewall-cmd --permanent --add-service=nfs3

# 重新加载
sudo firewall-cmd --reload

# 查看规则
sudo firewall-cmd --list-all
```

---

## 🔄 第五部分：重启测试

**⚠️ 建议在生产环境非高峰期进行重启测试**

### 在 NFS 服务器上

```bash
# 重启服务器
sudo reboot
```

### 在所有客户端上

```bash
# 重启服务器
sudo reboot
```

### 重启后验证

```bash
# 检查挂载是否自动恢复
df -h | grep /data/share

# 如果没有自动挂载，手动执行
sudo mount -a
```

---

## 🚨 故障排查

### 问题 1: 无法挂载 - mount.nfs: Permission denied

**原因**: 客户端没有安装 nfs-common/nfs-utils

**解决**:
```bash
# Ubuntu/Debian
sudo apt install -y nfs-common

# CentOS/RHEL  
sudo yum install -y nfs-utils
```

### 问题 2: 无法挂载 - mount.nfs: Connection timed out

**原因**: 网络不通或防火墙阻止

**解决**:
```bash
# 1. 检查网络
ping <NFS服务器IP>

# 2. 检查端口
telnet <NFS服务器IP> 2049

# 3. 检查服务器防火墙
sudo iptables -L -n | grep -E '2049|111'
```

### 问题 3: 挂载成功但无法写入

**原因**: 权限配置问题

**解决**:
```bash
# 检查服务器端权限
ls -ld /data/nfs

# 检查导出配置
sudo exportfs -v

# 重新应用配置
sudo exportfs -ra

# 客户端重新挂载
sudo umount /data/share
sudo mount /data/share
```

### 问题 4: 重启后挂载丢失

**原因**: fstab 配置问题

**解决**:
```bash
# 检查 fstab 配置
cat /etc/fstab | grep /data/share

# 确保有 _netdev 选项
grep _netdev /etc/fstab | grep /data/share

# 检查 remote-fs 服务
systemctl status remote-fs.target
systemctl enable remote-fs.target
```

### 问题 5: UID/GID 不匹配导致权限混乱

**原因**: 不同服务器的用户 UID/GID 不一致

**解决**:
```bash
# 在所有服务器上统一创建用户
sudo groupadd -g 65534 nfsgroup
sudo useradd -u 65534 -g nfsgroup nfsuser
```

---

## 📝 配置检查清单

部署完成后，请确认以下所有项：

### NFS 服务器 (生产服务器)

- [ ] 已安装 nfs-kernel-server 或 nfs-utils
- [ ] 已创建 nfsuser (UID: 65534) 和 nfsgroup (GID: 65534)
- [ ] /data/nfs 目录存在，所有者为 nfsuser:nfsgroup
- [ ] /etc/exports 已配置（⚠️ 网段已替换为实际值）
- [ ] /etc/idmapd.conf 已配置
- [ ] NFS 服务已启动并设置为开机自启
- [ ] `exportfs -v` 显示正确的导出配置
- [ ] 防火墙已开放 NFS 相关端口

### NFS 客户端

- [ ] 已安装 nfs-common 或 nfs-utils
- [ ] 已创建 nfsuser (UID: 65534) 和 nfsgroup (GID: 65534)
- [ ] /data/share 目录已创建
- [ ] /etc/fstab 已配置（⚠️ IP 已替换为实际值）
- [ ] /etc/fstab 包含 _netdev 选项
- [ ] `df -h` 显示 /data/share 已挂载
- [ ] 可以在 /data/share 中创建和读取文件
- [ ] remote-fs.target 已启用
- [ ] 重启后挂载自动恢复

---

## 📞 支持信息

**配置文件位置**:
- 服务器导出: `/etc/exports`
- 客户端挂载: `/etc/fstab`  
- 用户映射: `/etc/idmapd.conf`

**常用命令**:
```bash
# 服务器 - 查看导出
sudo exportfs -v

# 服务器 - 查看连接客户端
sudo showmount -a

# 客户端 - 查看挂载
df -h | grep /data/share

# 客户端 - 测试写入
echo "test" | sudo tee /data/share/test.txt

# 重新挂载
sudo umount /data/share && sudo mount -a
```

**本手册版本**: 1.0  
**最后更新**: 2026-06-10
