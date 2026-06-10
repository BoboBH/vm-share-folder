#!/usr/bin/env python3
"""
通过 SSH 在远程虚拟机上执行脚本
"""
import paramiko
import sys
import time

def run_script_on_vm(host, username, password, script_content, sudo_password=None):
    """通过 SSH 在远程主机上执行脚本"""
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())

    try:
        print(f"连接到 {host}...")
        client.connect(host, username=username, password=password, timeout=60)

        # 清理 apt 锁
        print("清理 apt 锁...")
        chan = client.invoke_shell()
        time.sleep(0.5)

        cleanup_cmd = f'unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY; echo "{sudo_password}" | sudo -S kill -9 8516 2>/dev/null; echo "{sudo_password}" | sudo -S pkill -9 unattended-upgr 2>/dev/null; echo "{sudo_password}" | sudo -S rm -f /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/lib/apt/lists/lock\n'
        chan.send(cleanup_cmd)
        time.sleep(1)
        chan.close()

        # 创建临时脚本文件
        script_file = '/tmp/nfs_setup.sh'
        sftp = client.open_sftp()
        with sftp.file(script_file, 'w') as f:
            f.write(script_content)
        sftp.close()

        # 使脚本可执行
        client.exec_command(f'chmod +x {script_file}')

        # 执行脚本（需要 sudo 权限）
        print(f"执行脚本...")
        chan = client.invoke_shell()
        time.sleep(0.5)

        # 取消代理并执行脚本
        cmd = f'unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY; sudo bash {script_file}\n'
        chan.send(cmd)
        time.sleep(0.5)

        # 如果需要密码
        if sudo_password:
            chan.send(f'{sudo_password}\n')
            time.sleep(0.3)

        # 读取输出
        output = ""
        while True:
            if chan.recv_ready():
                chunk = chan.recv(4096).decode('utf-8', errors='ignore')
                output += chunk
                print(chunk, end='', flush=True)
            if chan.exit_status_ready():
                break
            time.sleep(0.2)

        # 获取退出状态
        exit_status = chan.recv_exit_status()
        chan.close()

        return output, exit_status

    except Exception as e:
        print(f"Error: {e}")
        import traceback
        traceback.print_exc()
        return None, -1
    finally:
        client.close()

if __name__ == "__main__":
    if len(sys.argv) < 5:
        print("Usage: python run-vm-cmd.py <host> <username> <password> <script_file> [sudo_password]")
        sys.exit(1)

    host = sys.argv[1]
    username = sys.argv[2]
    password = sys.argv[3]
    script_file = sys.argv[4]
    sudo_password = sys.argv[5] if len(sys.argv) > 5 else None

    # 读取脚本内容
    with open(script_file, 'r', encoding='utf-8') as f:
        script_content = f.read()

    # 执行脚本
    output, exit_code = run_script_on_vm(host, username, password, script_content, sudo_password)

    sys.exit(exit_code if exit_code >= 0 else 1)
