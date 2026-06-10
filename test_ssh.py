import paramiko
import sys

print('Testing SSH connection to 192.168.0.122...')

try:
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect('192.168.0.122', username='bobo', password='791013', timeout=30)

    stdin, stdout, stderr = client.exec_command('whoami && hostname')
    output = stdout.read().decode().strip()
    error = stderr.read().decode().strip()

    print(f'Output: {output}')
    if error:
        print(f'Error: {error}')

    client.close()
    print('Done')

except Exception as e:
    print(f'Error: {e}')
    import traceback
    traceback.print_exc()
    sys.exit(1)
