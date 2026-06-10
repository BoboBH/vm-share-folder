#!/usr/bin/env python3
"""
从 vm01 复制 NFS 二进制文件到本地，然后安装到 vm02
"""
import paramiko
import sys
import os
import time

VM1 = {'host': '192.168.0.122', 'user': 'bobo', 'password': '791013'}
VM2 = {'host': '192.168.0.123', 'user': 'bobo', 'password': '123456'}

FILES_TO_COPY = [
    ('/usr/sbin/mount.nfs', 'mount.nfs'),
    ('/usr/sbin/showmount', 'showmount'),
]

def download_file(client, remote_path, local_path):
    """从远程主机下载文件"""
    sftp = client.open_sftp()
    try:
        with sftp.file(remote_path, 'rb') as f:
            data = f.read()
        with open(local_path, 'wb') as f:
            f.write(data)
        print(f"[OK] Download: {remote_path} -> {local_path}")
        return True
    except Exception as e:
        print(f"[FAIL] Download: {remote_path} - {e}")
        return False
    finally:
        sftp.close()

def upload_file(client, local_path, remote_path):
    """上传文件到远程主机"""
    sftp = client.open_sftp()
    try:
        with open(local_path, 'rb') as f:
            data = f.read()
        with sftp.file(remote_path, 'wb') as f:
            f.write(data)
        print(f"[OK] Upload: {local_path} -> {remote_path}")
        return True
    except Exception as e:
        print(f"[FAIL] Upload: {local_path} - {e}")
        return False
    finally:
        sftp.close()

def execute_remote(client, commands, sudo_password):
    """在远程主机执行命令"""
    chan = client.invoke_shell()
    time.sleep(0.5)

    # 发送命令
    chan.send(commands + '\n')
    time.sleep(0.5)

    # 等待密码提示
    output = ""
    start = time.time()
    while time.time() - start < 10:
        if chan.recv_ready():
            chunk = chan.recv(4096).decode('utf-8', errors='ignore')
            output += chunk
            print(chunk, end='', flush=True)

            # 检查是否需要密码
            if '[sudo] password for' in chunk:
                chan.send(sudo_password + '\n')
                time.sleep(0.5)

        if chan.exit_status_ready():
            break
        time.sleep(0.1)
    chan.close()
    return output

def main():
    print("=== NFS Binary Transfer Tool ===")
    print()

    # 使用当前目录作为临时目录
    temp_dir = os.getcwd()

    # 步骤 1: 从 vm01 下载文件
    print("Step 1: Download from vm01")
    client1 = paramiko.SSHClient()
    client1.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client1.connect(VM1['host'], username=VM1['user'], password=VM1['password'], timeout=30)

    downloaded_files = []
    for remote, fname in FILES_TO_COPY:
        local = os.path.join(temp_dir, fname)
        if download_file(client1, remote, local):
            downloaded_files.append((local, fname))
    client1.close()

    if not downloaded_files:
        print("ERROR: No files downloaded")
        return 1

    print()

    # 步骤 2: 上传到 vm02
    print("Step 2: Upload to vm02")
    client2 = paramiko.SSHClient()
    client2.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client2.connect(VM2['host'], username=VM2['user'], password=VM2['password'], timeout=30)

    for local, fname in downloaded_files:
        upload_file(client2, local, '/tmp/' + fname)

    print()

    # 步骤 3: 在 vm02 上执行安装
    print("Step 3: Install and mount on vm02")
    commands = f'''
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY
sudo -S mkdir -p /usr/sbin /sbin << 'EOF'
{VM2['password']}
EOF

sudo -S cp /tmp/mount.nfs /usr/sbin/ << 'EOF'
{VM2['password']}
EOF

sudo -S cp /tmp/showmount /usr/sbin/ << 'EOF'
{VM2['password']}
EOF

sudo -S ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs << 'EOF'
{VM2['password']}
EOF

sudo -S ln -sf /usr/sbin/mount.nfs /sbin/mount.nfs4 << 'EOF'
{VM2['password']}
EOF

sudo -S chmod +x /usr/sbin/mount.nfs /sbin/mount.nfs /usr/sbin/showmount << 'EOF'
{VM2['password']}
EOF

sudo -S mkdir -p /data/share << 'EOF'
{VM2['password']}
EOF

echo "Attempting mount..."
sudo -S mount -t nfs 192.168.0.122:/data/nfs /data/share 2>&1 << 'EOF'
{VM2['password']}
EOF

echo ""
echo "Mount status:"
df -h | grep /data/share || echo "Not mounted"

echo ""
echo "Configure fstab..."
if ! grep -q /data/share /etc/fstab; then
    echo "192.168.0.122:/data/nfs /data/share nfs defaults,_netdev 0 0" | sudo -S tee -a /etc/fab << 'EOF'
{VM2['password']}
EOF
fi

echo "Done!"
'''

    execute_remote(client2, commands, VM2['password'])
    client2.close()

    print()
    print("=== Complete ===")
    return 0

if __name__ == "__main__":
    sys.exit(main())
