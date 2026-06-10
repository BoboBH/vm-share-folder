#!/usr/bin/env python3
"""
SSH 远程执行脚本
支持密码认证
"""
import paramiko
import sys
import time

def run_ssh_command(host, username, password, command, timeout=30):
    """通过 SSH 执行命令"""
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())

    try:
        client.connect(host, username=username, password=password, timeout=timeout)
        stdin, stdout, stderr = client.exec_command(command, timeout=timeout)

        # 读取输出
        output = stdout.read().decode('utf-8', errors='ignore')
        error = stderr.read().decode('utf-8', errors='ignore')
        exit_code = stdout.channel.recv_exit_status()

        return output, error, exit_code
    finally:
        client.close()

def run_interactive_script(host, username, password, script_content, timeout=120):
    """通过 SSH 执行交互式脚本"""
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())

    try:
        client.connect(host, username=username, password=password, timeout=timeout)

        # 创建 PTY 以支持交互
        channel = client.invoke_shell()
        time.sleep(0.5)

        # 发送脚本内容
        channel.send(f"cat > /tmp/setup.sh << 'EOFSCRIPT'\n{script_content}\nEOFSCRIPT\n")
        time.sleep(0.3)

        # 执行脚本
        channel.send(f"sudo bash /tmp/setup.sh\n")
        time.sleep(0.3)

        # 收集输出
        output = ""
        while True:
            if channel.recv_ready():
                output += channel.recv(1024).decode('utf-8', errors='ignore')
            if channel.exit_status_ready():
                break
            time.sleep(0.1)

        return output, 0
    finally:
        client.close()

if __name__ == "__main__":
    if len(sys.argv) < 5:
        print("Usage: python run-ssh.py <host> <username> <password> <command>")
        sys.exit(1)

    host = sys.argv[1]
    username = sys.argv[2]
    password = sys.argv[3]
    command = sys.argv[4]

    output, error, exit_code = run_ssh_command(host, username, password, command)

    print(output)
    if error:
        print(f"ERROR: {error}", file=sys.stderr)

    sys.exit(exit_code)
